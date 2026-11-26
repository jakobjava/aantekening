#include "xwayland_fallback.h"

#include <gdk/gdkwayland.h>
#include <gtk/gtk.h>
#include <unistd.h>

#include <cerrno>
#include <cstring>

// Whether GTK can make an OpenGL context on its display, asked as Flutter's
// view asks when it is realized: for a window's context, made and realized.
// The window is never shown.
static gboolean can_draw_with_opengl(GdkDisplay* display, GError** error) {
  GdkWindowAttr attributes = {};
  attributes.window_type = GDK_WINDOW_TOPLEVEL;
  attributes.wclass = GDK_INPUT_OUTPUT;
  attributes.width = 1;
  attributes.height = 1;
  GdkWindow* window = gdk_window_new(
      gdk_screen_get_root_window(gdk_display_get_default_screen(display)),
      &attributes, 0);
  GdkGLContext* context = gdk_window_create_gl_context(window, error);
  gboolean drawn = context != nullptr && gdk_gl_context_realize(context, error);
  g_clear_object(&context);
  gdk_window_destroy(window);
  return drawn;
}

// Whether there is an X server to start again under: DISPLAY names one, and
// a local one, ":0" or ":1.0", is listening on its socket. Sway and GNOME
// listen there before they start XWayland, on the first X window.
static gboolean has_x_server() {
  const gchar* display = g_getenv("DISPLAY");
  if (display == nullptr || display[0] == '\0') return FALSE;
  if (display[0] != ':') return TRUE;
  g_autofree gchar* number = g_strndup(display + 1, strcspn(display + 1, "."));
  g_autofree gchar* socket = g_strdup_printf("/tmp/.X11-unix/X%s", number);
  return g_file_test(socket, G_FILE_TEST_EXISTS);
}

void fall_back_to_xwayland_without_opengl(char** argv) {
  // Set by whoever started the app, or by this when it started it again.
  if (g_getenv("GDK_BACKEND") != nullptr) return;
  if (!has_x_server()) return;
  if (!gtk_init_check(nullptr, nullptr)) return;

  GdkDisplay* display = gdk_display_get_default();
  if (!GDK_IS_WAYLAND_DISPLAY(display)) return;

  g_autoptr(GError) error = nullptr;
  if (can_draw_with_opengl(display, &error)) return;

  // Mesa 26.3.1, for one, offers GTK 3 nothing to draw on under Wayland,
  // and under XWayland it does.
  g_warning("Can't draw with OpenGL under Wayland (%s); "
            "starting again under XWayland",
            error != nullptr ? error->message : "no reason given");
  g_setenv("GDK_BACKEND", "x11", TRUE);
  execv("/proc/self/exe", argv);
  int failure = errno;
  // Carries on under Wayland, as it would have; what it starts doesn't.
  g_unsetenv("GDK_BACKEND");
  g_warning("Couldn't start again under XWayland: %s", g_strerror(failure));
}
