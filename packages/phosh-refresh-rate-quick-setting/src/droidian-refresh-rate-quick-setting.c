/*
 * A quick setting that switches the display between the refresh rates its
 * panel offers (droidian-graphics-addon; from stone-droidian's 120/60 Hz tile
 * and spacewar-droidian's 60/90/120 Hz one).
 *
 * /usr/lib/droidian-graphics/display-mode.py talks to Qualcomm's composer
 * (vendor.display.config IDisplayConfig): "list" gives the panel's configs,
 * "get" the active one, "set <hz>" switches. The composer applies a new mode
 * at its next commit, and the tile's own redraw is that commit. A tap goes to
 * the next higher rate, and from the highest back to the lowest. With one
 * rate only (or no such composer) the tile hides itself.
 *
 * The choice is kept in /var/lib/droidian-graphics/refresh-rate (writable by
 * the user), which droidian-graphics-refresh-rate.service applies before phoc
 * starts.
 */

#include "phosh-plugin.h"
#include "quick-setting.h"
#include "status-icon.h"

#include <gio/gio.h>
#include <gtk/gtk.h>
#include <stdlib.h>

#define HELPER "/usr/lib/droidian-graphics/display-mode.py"

#define DROIDIAN_TYPE_REFRESH_RATE_QUICK_SETTING (droidian_refresh_rate_quick_setting_get_type ())
G_DECLARE_FINAL_TYPE (DroidianRefreshRateQuickSetting, droidian_refresh_rate_quick_setting,
                      DROIDIAN, REFRESH_RATE_QUICK_SETTING, PhoshQuickSetting)

struct _DroidianRefreshRateQuickSetting {
  PhoshQuickSetting  parent;

  PhoshStatusIcon   *info;
  int                rate;     /* the active rate; 0 while unknown */
  GArray            *rates;    /* the panel's rates, ascending */
  gboolean           busy;
  GCancellable      *cancel;
};

G_DEFINE_TYPE (DroidianRefreshRateQuickSetting, droidian_refresh_rate_quick_setting,
               PHOSH_TYPE_QUICK_SETTING);


#define SAVED_PATH "/var/lib/droidian-graphics/refresh-rate"

static gboolean
valid_rate (int rate)
{
  return rate >= 24 && rate <= 240;
}


/* The saved choice, or 0 if none */
static int
read_saved (void)
{
  g_autofree char *text = NULL;
  int rate;

  if (!g_file_get_contents (SAVED_PATH, &text, NULL, NULL))
    return 0;
  rate = atoi (text);
  return valid_rate (rate) ? rate : 0;
}


static void
write_saved (int rate)
{
  g_autofree char *text = g_strdup_printf ("%d\n", rate);
  g_autoptr (GError) error = NULL;

  /* In place: the user owns the file, not /var/lib/droidian-graphics, so a
   * temporary file and a rename (g_file_set_contents) would fail */
  if (!g_file_set_contents_full (SAVED_PATH, text, -1, G_FILE_SET_CONTENTS_NONE, 0644, &error))
    g_warning ("Can't save the refresh rate: %s", error->message);
}


static void
update_ui (DroidianRefreshRateQuickSetting *self)
{
  g_autofree char *label = NULL;

  if (self->rate)
    label = g_strdup_printf ("%d Hz", self->rate);
  else
    label = g_strdup ("…");

  phosh_status_icon_set_info (self->info, label);
  phosh_status_icon_set_icon_name (self->info, "video-display-symbolic");
  phosh_quick_setting_set_active (PHOSH_QUICK_SETTING (self),
                                  self->rates->len > 0 &&
                                  self->rate > g_array_index (self->rates, int, 0));
  gtk_widget_set_sensitive (GTK_WIDGET (self), !self->busy);
  /* A redraw is the frame at which the composer applies a new mode */
  gtk_widget_queue_draw (GTK_WIDGET (self));
}


static int
compare_int (gconstpointer a, gconstpointer b)
{
  return *(const int *) a - *(const int *) b;
}


/* The rate in the helper's "[*]#<index> <hz> Hz ..." line (the first line
 * of out), or 0. Columns are padded with several spaces. */
static int
parse_rate (const char *out)
{
  const char *p = out;

  if (p == NULL)
    return 0;
  while (*p == ' ' || *p == '*')
    p++;
  if (*p != '#')
    return 0;
  while (*p && *p != ' ' && *p != '\n')   /* the "#<index>" word */
    p++;
  while (*p == ' ')
    p++;
  return (int) (g_ascii_strtod (p, NULL) + 0.5);
}


/* The distinct rates in the helper's "list" output, one config a line:
 * "[*]#<index> <hz> Hz <w>x<h> ...", ascending */
static void
parse_rates (const char *out, GArray *rates)
{
  g_auto (GStrv) lines = NULL;

  g_array_set_size (rates, 0);
  if (out == NULL)
    return;
  lines = g_strsplit (out, "\n", -1);
  for (int i = 0; lines[i]; i++) {
    const char *l = lines[i];
    int rate;
    gboolean seen = FALSE;

    while (*l == ' ' || *l == '*')
      l++;
    if (*l != '#')
      continue;
    rate = parse_rate (l);
    if (!valid_rate (rate))
      continue;
    for (guint k = 0; k < rates->len; k++)
      seen |= g_array_index (rates, int, k) == rate;
    if (!seen)
      g_array_append_val (rates, rate);
  }
  g_array_sort (rates, compare_int);
}


/* rate: from the first line of the output, or 0; out: all of it, or NULL */
typedef void (*HelperDone) (DroidianRefreshRateQuickSetting *self, int rate, const char *out);

typedef struct {
  DroidianRefreshRateQuickSetting *self;
  HelperDone                    done;
} HelperCall;


static void
on_helper_done (GObject *source, GAsyncResult *res, gpointer user_data)
{
  HelperCall *call = user_data;
  g_autoptr (GError) error = NULL;
  g_autofree char *out = NULL;
  int rate = 0;
  gboolean ok = FALSE;

  if (g_subprocess_communicate_utf8_finish (G_SUBPROCESS (source), res, &out, NULL, &error)) {
    if (g_subprocess_get_if_exited (G_SUBPROCESS (source)) &&
        g_subprocess_get_exit_status (G_SUBPROCESS (source)) == 0) {
      ok = TRUE;
      rate = parse_rate (out);
    }
    else
      g_warning ("%s failed: %s", HELPER, out ? out : "");
  } else if (g_error_matches (error, G_IO_ERROR, G_IO_ERROR_CANCELLED)) {
    g_object_unref (call->self);
    g_free (call);
    return;
  } else {
    g_warning ("%s: %s", HELPER, error->message);
  }

  call->done (call->self, rate, ok ? out : NULL);
  g_object_unref (call->self);
  g_free (call);
}


static void
run_helper (DroidianRefreshRateQuickSetting *self, const char *arg1, const char *arg2,
            HelperDone done)
{
  g_autoptr (GError) error = NULL;
  g_autoptr (GSubprocess) proc = NULL;
  HelperCall *call;

  proc = g_subprocess_new (G_SUBPROCESS_FLAGS_STDOUT_PIPE | G_SUBPROCESS_FLAGS_STDERR_MERGE,
                           &error, HELPER, arg1, arg2, NULL);
  if (proc == NULL) {
    g_warning ("Can't run %s: %s", HELPER, error->message);
    done (self, 0, NULL);
    return;
  }

  call = g_new0 (HelperCall, 1);
  call->self = g_object_ref (self);
  call->done = done;
  g_subprocess_communicate_utf8_async (proc, NULL, self->cancel, on_helper_done, call);
}


static gboolean
has_rate (DroidianRefreshRateQuickSetting *self, int rate)
{
  for (guint i = 0; i < self->rates->len; i++)
    if (g_array_index (self->rates, int, i) == rate)
      return TRUE;
  return FALSE;
}


static void
on_set_done (DroidianRefreshRateQuickSetting *self, int rate, const char *out)
{
  self->busy = FALSE;
  if (rate)
    self->rate = rate;
  update_ui (self);
}


static void
set_rate (DroidianRefreshRateQuickSetting *self, int rate)
{
  g_autofree char *arg = g_strdup_printf ("%d", rate);

  self->busy = TRUE;
  update_ui (self);
  run_helper (self, "set", arg, on_set_done);
}


static void
on_get_done (DroidianRefreshRateQuickSetting *self, int rate, const char *out)
{
  int saved = read_saved ();

  self->busy = FALSE;
  self->rate = rate;
  /* droidian-graphics-refresh-rate.service applies the choice before phoc starts;
   * apply it here as well in case that did not happen */
  if (rate && saved && saved != rate && has_rate (self, saved)) {
    g_message ("Refresh rate %d Hz, applying the saved %d Hz", rate, saved);
    set_rate (self, saved);
    return;
  }
  update_ui (self);
}


static void
on_list_done (DroidianRefreshRateQuickSetting *self, int rate, const char *out)
{
  parse_rates (out, self->rates);
  if (self->rates->len < 2) {
    /* One rate, or no composer to ask: nothing to switch */
    g_message ("%u refresh rate(s) offered, hiding the tile", self->rates->len);
    self->busy = FALSE;
    gtk_widget_set_visible (GTK_WIDGET (self), FALSE);
    return;
  }
  run_helper (self, "get", NULL, on_get_done);
}


static void
on_clicked (DroidianRefreshRateQuickSetting *self)
{
  int target;

  if (self->busy || self->rate == 0 || self->rates->len < 2)
    return;

  /* The next higher rate, or from the highest back to the lowest */
  target = g_array_index (self->rates, int, 0);
  for (guint i = 0; i < self->rates->len; i++) {
    if (g_array_index (self->rates, int, i) > self->rate) {
      target = g_array_index (self->rates, int, i);
      break;
    }
  }
  write_saved (target);
  set_rate (self, target);
}


static void
droidian_refresh_rate_quick_setting_dispose (GObject *object)
{
  DroidianRefreshRateQuickSetting *self = DROIDIAN_REFRESH_RATE_QUICK_SETTING (object);

  g_cancellable_cancel (self->cancel);
  g_clear_object (&self->cancel);
  g_clear_pointer (&self->rates, g_array_unref);

  G_OBJECT_CLASS (droidian_refresh_rate_quick_setting_parent_class)->dispose (object);
}


static void
droidian_refresh_rate_quick_setting_class_init (DroidianRefreshRateQuickSettingClass *klass)
{
  GObjectClass *object_class = G_OBJECT_CLASS (klass);

  object_class->dispose = droidian_refresh_rate_quick_setting_dispose;
}


static void
droidian_refresh_rate_quick_setting_init (DroidianRefreshRateQuickSetting *self)
{
  self->cancel = g_cancellable_new ();
  self->rates = g_array_new (FALSE, FALSE, sizeof (int));
  self->info = g_object_new (PHOSH_TYPE_STATUS_ICON,
                             "visible", TRUE,
                             "pixel-size", 16,
                             NULL);
  /* Through the property: phosh does not export
   * phosh_quick_setting_set_status_icon() (its own plugins set it in
   * their UI templates), and a plugin calling it stops phosh at load */
  g_object_set (self, "status-icon", self->info, NULL);
  g_signal_connect_swapped (self, "clicked", G_CALLBACK (on_clicked), self);

  self->busy = TRUE;
  update_ui (self);
  run_helper (self, "list", NULL, on_list_done);
}


char **g_io_phosh_plugin_droidian_refresh_rate_quick_setting_query (void);

void
g_io_module_load (GIOModule *module)
{
  g_type_module_use (G_TYPE_MODULE (module));

  g_io_extension_point_implement (PHOSH_PLUGIN_EXTENSION_POINT_QUICK_SETTING_WIDGET,
                                  DROIDIAN_TYPE_REFRESH_RATE_QUICK_SETTING,
                                  PLUGIN_NAME,
                                  10);
}


void
g_io_module_unload (GIOModule *module)
{
}


char **
g_io_phosh_plugin_droidian_refresh_rate_quick_setting_query (void)
{
  char *extension_points[] = {PHOSH_PLUGIN_EXTENSION_POINT_QUICK_SETTING_WIDGET, NULL};

  return g_strdupv (extension_points);
}
