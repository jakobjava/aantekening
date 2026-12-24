#ifndef RUNNER_WINDOW_CHANNEL_H_
#define RUNNER_WINDOW_CHANNEL_H_

#include <flutter_linux/flutter_linux.h>

// Does what the app in [view] asks of its window over the channel
// "aantekening/window": "title" names it, with the name as argument, and
// "attention" asks the desktop to mark it, where it is not the one in use.
//
// On Wayland that is asked over xdg-activation, without having been
// clicked for it: a desktop then marks the window rather than giving it
// the keyboard. GTK 3's own way, the urgency hint, is only for X11.
void window_channel_listen(FlView* view);

#endif  // RUNNER_WINDOW_CHANNEL_H_
