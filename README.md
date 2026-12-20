# droidian-graphics-addon

The graphics stack from stone-droidian and spacewar-droidian, as an addon any Droidian phone can install with apt:

- compositor fixes for phoc's hwcomposer backend (120 Hz pacing, screenshots, Android buffer lifetimes, rotated buffers);
- X11 programs on the GPU through Xwayland, with flips;
- on Qualcomm phones (Adreno, KGSL): Vulkan 1.3 (Turnip), OpenGL 4.6 for one program (Zink), the GPU governor and a refresh-rate tile;
- tools to measure and check all of it.

Status: being assembled. `docs/design.md` has the plan.
