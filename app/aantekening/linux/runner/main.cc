#include "my_application.h"
#include "xwayland_fallback.h"

int main(int argc, char** argv) {
  g_autoptr(MyApplication) app = my_application_new();
  fall_back_to_xwayland_without_opengl(argv);
  return g_application_run(G_APPLICATION(app), argc, argv);
}
