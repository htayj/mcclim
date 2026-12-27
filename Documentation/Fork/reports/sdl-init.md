# Start SDL2 video and events, not every subsystem

## For applications

Opening the first SDL2 port used to start audio, game controllers, joysticks,
haptics, sensors and timers too. McCLIM makes no requests of those subsystems.
`beep` goes to `medium-beep`, which does nothing on the basic medium used by
SDL2. CLIM timers use the event queue, not SDL timer callbacks.

An application using SDL audio itself must now call
`SDL_InitSubSystem(SDL_INIT_AUDIO)` and check its return code before opening a
device. The same applies to other extra subsystems. Close the devices and pair
successful calls with `SDL_QuitSubSystem` before destroying the last McCLIM port.
The SDL2 context is shared. As before, the last port calls `SDL_Quit`, which shuts
down **all** initialized SDL subsystems. Do not call `SDL_Quit` while a port is live.

## Measurement

Three fresh SBCL 2.6.8 processes per mask, private Xvfb, SDL2 already loaded,
medians in milliseconds. Timers nest; do not add columns. The thread that starts
SDL2 notifies the waiting opener just before returning from `%init-sdl2`.

| Requested | `SDL_Init` | `%init-sdl2` | `%init-port` | `find-port` |
|---|---:|---:|---:|---:|
| Everything | 183.7 | 184.2 | 188.5 | 197.0 |
| Video, events and audio | 22.5 | 23.0 | 26.6 | 34.5 |
| Video and events | 13.7 | 14.1 | 17.8 | 25.5 |

This was inside `SDL_Init`, not loading the library or creating the event thread.
The separate `find-graft` after opening the port took 13 ms before and after,
including requests for display bounds and DPI. The three calls of `SDL_Init`
with the new mask took 13.7, 13.1 and 15.6 ms. No single remaining device subsystem
was isolated as the source of the difference.

`port-reopen` checks two independent ports on the shared SDL2 loop. It reads the
subsystem mask, closes one port, gets the display size on the other, checks shutdown
after the last port and opens a fresh window. With the old initialization its check
of `SDL_WasInit(0)` failed: 62001 instead of 16416. The CLX run checks reopening
without making any SDL calls.
