#include "window_channel.h"

#include <gdk/gdkwayland.h>

#include <cstring>

#include "protocols/xdg-activation-v1-client-protocol.h"

namespace {

struct WindowChannel {
  GtkWidget* view = nullptr;
  FlMethodChannel* channel = nullptr;
  xdg_activation_v1* activation = nullptr;
};

// The window the view is in.
GtkWindow* window_of(WindowChannel* self) {
  return GTK_WINDOW(gtk_widget_get_toplevel(self->view));
}

void token_done(void* data,
                xdg_activation_token_v1* asked,
                const char* token) {
  auto* self = static_cast<WindowChannel*>(data);
  GdkWindow* window =
      gtk_widget_get_window(GTK_WIDGET(window_of(self)));
  if (window != nullptr) {
    xdg_activation_v1_activate(self->activation, token,
                               gdk_wayland_window_get_wl_surface(window));
  }
  xdg_activation_token_v1_destroy(asked);
}

const xdg_activation_token_v1_listener token_listener = {token_done};

void ask_for_attention(WindowChannel* self) {
  GtkWindow* window = window_of(self);
  if (gtk_window_is_active(window)) {
    return;
  }
  if (self->activation == nullptr) {
    gtk_window_set_urgency_hint(window, TRUE);
    return;
  }
  xdg_activation_token_v1* token =
      xdg_activation_v1_get_activation_token(self->activation);
  xdg_activation_token_v1_add_listener(token, &token_listener, self);
  xdg_activation_token_v1_commit(token);
}

void method_called(FlMethodChannel* channel,
                   FlMethodCall* call,
                   gpointer data) {
  auto* self = static_cast<WindowChannel*>(data);
  const gchar* method = fl_method_call_get_name(call);
  FlValue* argument = fl_method_call_get_args(call);
  if (strcmp(method, "title") == 0 && argument != nullptr &&
      fl_value_get_type(argument) == FL_VALUE_TYPE_STRING) {
    gtk_window_set_title(window_of(self), fl_value_get_string(argument));
  } else if (strcmp(method, "attention") == 0) {
    ask_for_attention(self);
  } else {
    fl_method_call_respond_not_implemented(call, nullptr);
    return;
  }
  fl_method_call_respond_success(call, nullptr, nullptr);
}

void global(void* data,
            wl_registry* registry,
            uint32_t name,
            const char* interface,
            uint32_t version) {
  auto* self = static_cast<WindowChannel*>(data);
  if (strcmp(interface, xdg_activation_v1_interface.name) == 0) {
    self->activation = static_cast<xdg_activation_v1*>(
        wl_registry_bind(registry, name, &xdg_activation_v1_interface, 1));
  }
}

void global_remove(void* data, wl_registry* registry, uint32_t name) {}

const wl_registry_listener registry_listener = {global, global_remove};

// Looks up how a window asks for attention, on a queue of its own, so that
// waiting for the answer hands none of GDK's own events on early.
void find_activation(WindowChannel* self) {
  GdkDisplay* display = gtk_widget_get_display(self->view);
  if (!GDK_IS_WAYLAND_DISPLAY(display)) {
    return;
  }
  wl_display* wayland = gdk_wayland_display_get_wl_display(display);
  wl_event_queue* queue = wl_display_create_queue(wayland);
  auto* wrapped = static_cast<wl_display*>(wl_proxy_create_wrapper(wayland));
  wl_proxy_set_queue(reinterpret_cast<wl_proxy*>(wrapped), queue);
  wl_registry* registry = wl_display_get_registry(wrapped);
  wl_registry_add_listener(registry, &registry_listener, self);
  wl_display_roundtrip_queue(wayland, queue);
  wl_registry_destroy(registry);
  wl_proxy_wrapper_destroy(wrapped);
  if (self->activation != nullptr) {
    // Its answers come with GDK's own events.
    wl_proxy_set_queue(reinterpret_cast<wl_proxy*>(self->activation),
                       nullptr);
  }
  wl_event_queue_destroy(queue);
}

}  // namespace

void window_channel_listen(FlView* view) {
  // Kept for as long as the app runs.
  auto* self = new WindowChannel();
  self->view = GTK_WIDGET(view);
  find_activation(self);
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  self->channel = fl_method_channel_new(
      fl_engine_get_binary_messenger(fl_view_get_engine(view)),
      "aantekening/window", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(self->channel, method_called,
                                            self, nullptr);
}
