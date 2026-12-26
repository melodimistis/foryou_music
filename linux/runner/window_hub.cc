#include "window_hub.h"

#include <glib/gstdio.h>

#include <cstring>

#ifdef GDK_WINDOWING_X11
#include <gdk/gdkx.h>
#endif
#ifdef GDK_WINDOWING_WAYLAND
#include <gdk/gdkwayland.h>
#endif

namespace {

constexpr char kChannel[] = "foryou/windows";
constexpr char kPressKey[] = "foryou-press";
constexpr char kOnTopFlag[] = "player-on-top";
constexpr char kPlayerTitle[] = "ForYou Music Player";
constexpr int kPlayerMinWidth = 150;
constexpr int kPlayerMinHeight = 96;

struct Hub {
  GtkApplication* app = nullptr;
  GtkWindow* main = nullptr;
  FlView* main_view = nullptr;
  GtkWindow* player = nullptr;
  FlView* player_view = nullptr;
  FlMethodChannel* channel = nullptr;
  gboolean custom_frame = TRUE;
};

Hub hub;

gboolean is_x11() {
#ifdef GDK_WINDOWING_X11
  return GDK_IS_X11_DISPLAY(gdk_display_get_default());
#else
  return FALSE;
#endif
}

gchar* on_top_flag_path() {
  return g_build_filename(g_get_user_config_dir(), APPLICATION_ID, kOnTopFlag,
                          nullptr);
}

gboolean wayland_session() {
  const gchar* wayland = g_getenv("WAYLAND_DISPLAY");
  return wayland != nullptr && wayland[0] != '\0';
}

gboolean ignores_on_top() {
  const gchar* desktop = g_getenv("XDG_CURRENT_DESKTOP");
  if (desktop == nullptr) return FALSE;
  g_autofree gchar* lower = g_ascii_strdown(desktop, -1);
  return strstr(lower, "cosmic") != nullptr;
}

void remember_on_top(gboolean on) {
  g_autofree gchar* path = on_top_flag_path();
  if (on) {
    g_autofree gchar* dir = g_path_get_dirname(path);
    g_mkdir_with_parents(dir, 0700);
    g_file_set_contents(path, "1", 1, nullptr);
  } else {
    g_unlink(path);
  }
}

gboolean is_composited(GtkWindow* window) {
  return gdk_screen_is_composited(gtk_window_get_screen(window));
}

void use_rgba(GtkWindow* window) {
  GdkScreen* screen = gtk_window_get_screen(window);
  GdkVisual* visual = gdk_screen_get_rgba_visual(screen);
  if (visual != nullptr && gdk_screen_is_composited(screen)) {
    gtk_widget_set_visual(GTK_WIDGET(window), visual);
  }
}

void paint_view(FlView* view) {
  GdkRGBA color;
  gdk_rgba_parse(&color, hub.custom_frame ? "rgba(0,0,0,0)" : "#000000");
  fl_view_set_background_color(view, &color);
}

void announce_frame(GtkWidget* widget, gpointer) {
#ifdef GDK_WINDOWING_WAYLAND
  GdkWindow* gdk_window = gtk_widget_get_window(widget);
  if (gdk_window == nullptr || !GDK_IS_WAYLAND_WINDOW(gdk_window)) return;
  if (hub.custom_frame) {
    gdk_wayland_window_announce_csd(gdk_window);
  } else {
    gdk_wayland_window_announce_ssd(gdk_window);
  }
#endif
}

void apply_frame(GtkWindow* window, FlView* view) {
  gtk_window_set_decorated(window, !hub.custom_frame);
  if (gtk_widget_get_realized(GTK_WIDGET(window))) {
    announce_frame(GTK_WIDGET(window), nullptr);
  } else {
    g_signal_connect_after(window, "realize", G_CALLBACK(announce_frame),
                           nullptr);
  }
  gtk_widget_set_app_paintable(GTK_WIDGET(window), hub.custom_frame);
  paint_view(view);
}

int64_t view_id(GtkWindow* window) {
  if (window == hub.main && hub.main_view != nullptr) {
    return fl_view_get_id(hub.main_view);
  }
  if (window == hub.player && hub.player_view != nullptr) {
    return fl_view_get_id(hub.player_view);
  }
  return -1;
}

GtkWindow* window_of(FlValue* args) {
  if (args == nullptr || fl_value_get_type(args) != FL_VALUE_TYPE_MAP) {
    return hub.main;
  }
  FlValue* view = fl_value_lookup_string(args, "view");
  if (view == nullptr || fl_value_get_type(view) != FL_VALUE_TYPE_INT) {
    return hub.main;
  }
  int64_t id = fl_value_get_int(view);
  if (hub.player != nullptr && hub.player_view != nullptr &&
      fl_view_get_id(hub.player_view) == id) {
    return hub.player;
  }
  return hub.main;
}

int64_t int_arg(FlValue* args, const char* key, int64_t fallback) {
  if (args == nullptr || fl_value_get_type(args) != FL_VALUE_TYPE_MAP) {
    return fallback;
  }
  FlValue* value = fl_value_lookup_string(args, key);
  if (value == nullptr) return fallback;
  if (fl_value_get_type(value) == FL_VALUE_TYPE_INT) {
    return fl_value_get_int(value);
  }
  if (fl_value_get_type(value) == FL_VALUE_TYPE_FLOAT) {
    return static_cast<int64_t>(fl_value_get_float(value));
  }
  return fallback;
}

gboolean bool_arg(FlValue* args, const char* key, gboolean fallback) {
  if (args == nullptr || fl_value_get_type(args) != FL_VALUE_TYPE_MAP) {
    return fallback;
  }
  FlValue* value = fl_value_lookup_string(args, key);
  if (value == nullptr || fl_value_get_type(value) != FL_VALUE_TYPE_BOOL) {
    return fallback;
  }
  return fl_value_get_bool(value);
}

void tell(const char* method, FlValue* args) {
  if (hub.channel == nullptr) {
    fl_value_unref(args);
    return;
  }
  fl_method_channel_invoke_method(hub.channel, method, args, nullptr, nullptr,
                                  nullptr);
  fl_value_unref(args);
}

void tell_state(GtkWindow* window, GdkWindowState state) {
  int64_t id = view_id(window);
  if (id < 0) return;
  const GdkWindowState tiled = static_cast<GdkWindowState>(
      GDK_WINDOW_STATE_TILED | GDK_WINDOW_STATE_TOP_TILED |
      GDK_WINDOW_STATE_RIGHT_TILED | GDK_WINDOW_STATE_BOTTOM_TILED |
      GDK_WINDOW_STATE_LEFT_TILED);
  FlValue* args = fl_value_new_map();
  fl_value_set_string_take(args, "view", fl_value_new_int(id));
  fl_value_set_string_take(
      args, "maximized",
      fl_value_new_bool((state & GDK_WINDOW_STATE_MAXIMIZED) != 0));
  fl_value_set_string_take(
      args, "fullscreen",
      fl_value_new_bool((state & GDK_WINDOW_STATE_FULLSCREEN) != 0));
  fl_value_set_string_take(args, "tiled",
                           fl_value_new_bool((state & tiled) != 0));
  fl_value_set_string_take(
      args, "focused",
      fl_value_new_bool((state & GDK_WINDOW_STATE_FOCUSED) != 0));
  tell("state", args);
}

gboolean on_press(GSignalInvocationHint*, guint count, const GValue* params,
                  gpointer) {
  if (count < 2) return TRUE;
  GObject* target = static_cast<GObject*>(g_value_get_object(&params[0]));
  GdkEvent* event = static_cast<GdkEvent*>(g_value_get_boxed(&params[1]));
  if (target == nullptr || event == nullptr || !GTK_IS_WIDGET(target)) {
    return TRUE;
  }
  GtkWidget* top = gtk_widget_get_toplevel(GTK_WIDGET(target));
  if (GTK_IS_WINDOW(top) && event->type == GDK_BUTTON_PRESS) {
    g_object_set_data_full(G_OBJECT(top), kPressKey, gdk_event_copy(event),
                           reinterpret_cast<GDestroyNotify>(gdk_event_free));
  }
  return TRUE;
}

void hook_presses() {
  static gboolean hooked = FALSE;
  if (hooked) return;
  hooked = TRUE;
  g_signal_add_emission_hook(
      g_signal_lookup("button-press-event", GTK_TYPE_WIDGET), 0, on_press,
      nullptr, nullptr);
}

gboolean on_state(GtkWidget* widget, GdkEventWindowState* event, gpointer) {
  tell_state(GTK_WINDOW(widget), event->new_window_state);
  return FALSE;
}

gboolean on_configure(GtkWidget* widget, GdkEventConfigure* event, gpointer) {
  if (!is_x11() || GTK_WINDOW(widget) != hub.player) return FALSE;
  gint x = 0;
  gint y = 0;
  gtk_window_get_position(GTK_WINDOW(widget), &x, &y);
  FlValue* args = fl_value_new_map();
  fl_value_set_string_take(args, "x", fl_value_new_int(x));
  fl_value_set_string_take(args, "y", fl_value_new_int(y));
  tell("playerMoved", args);
  return FALSE;
}

gboolean on_player_delete(GtkWidget*, GdkEvent*, gpointer) {
  tell("playerCloseRequested", fl_value_new_null());
  return TRUE;
}

void on_player_destroy(GtkWidget* widget, gpointer) {
  if (GTK_WINDOW(widget) == hub.player) {
    hub.player = nullptr;
    hub.player_view = nullptr;
  }
}

void on_main_destroy(GtkWidget*, gpointer) {
  if (hub.player != nullptr) {
    GtkWidget* player = GTK_WIDGET(hub.player);
    hub.player = nullptr;
    hub.player_view = nullptr;
    gtk_widget_destroy(player);
  }
  hub.main = nullptr;
  hub.main_view = nullptr;
}

void on_first_frame(GtkWidget* view, gpointer) {
  GtkWidget* window = gtk_widget_get_toplevel(view);
  gtk_widget_show(window);
  gtk_window_present(GTK_WINDOW(window));
}

void watch(GtkWindow* window) {
  gtk_widget_add_events(GTK_WIDGET(window), GDK_STRUCTURE_MASK);
  g_signal_connect(window, "window-state-event", G_CALLBACK(on_state),
                   nullptr);
}

GdkEvent* last_press(GtkWindow* window) {
  return static_cast<GdkEvent*>(
      g_object_get_data(G_OBJECT(window), kPressKey));
}

void release_pointer(GdkEvent* press) {
  GdkEvent* release = gdk_event_copy(press);
  release->type = GDK_BUTTON_RELEASE;
  gtk_main_do_event(release);
  gdk_event_free(release);
}

gboolean start_move(GtkWindow* window) {
  GdkEvent* press = last_press(window);
  if (press == nullptr) return FALSE;
  gtk_window_begin_move_drag(window, press->button.button,
                             static_cast<gint>(press->button.x_root),
                             static_cast<gint>(press->button.y_root),
                             press->button.time);
  release_pointer(press);
  return TRUE;
}

gboolean start_resize(GtkWindow* window, int64_t edge) {
  GdkEvent* press = last_press(window);
  if (press == nullptr || edge < GDK_WINDOW_EDGE_NORTH_WEST ||
      edge > GDK_WINDOW_EDGE_SOUTH_EAST) {
    return FALSE;
  }
  gtk_window_begin_resize_drag(window, static_cast<GdkWindowEdge>(edge),
                               press->button.button,
                               static_cast<gint>(press->button.x_root),
                               static_cast<gint>(press->button.y_root),
                               press->button.time);
  release_pointer(press);
  return TRUE;
}

gboolean window_menu(GtkWindow* window) {
  GdkEvent* press = last_press(window);
  GdkWindow* gdk_window = gtk_widget_get_window(GTK_WIDGET(window));
  if (press == nullptr || gdk_window == nullptr) return FALSE;
  return gdk_window_show_window_menu(gdk_window, press);
}

FlValue* setup(FlValue* args) {
  hub.custom_frame = bool_arg(args, "customFrame", TRUE);
  remember_on_top(bool_arg(args, "onTop", FALSE));
  if (hub.main != nullptr && hub.main_view != nullptr) {
    apply_frame(hub.main, hub.main_view);
  }
  gchar* layout = nullptr;
  g_object_get(gtk_settings_get_default(), "gtk-decoration-layout", &layout,
               nullptr);
  FlValue* result = fl_value_new_map();
  fl_value_set_string_take(
      result, "composited",
      fl_value_new_bool(hub.main != nullptr && is_composited(hub.main)));
  fl_value_set_string_take(result, "x11", fl_value_new_bool(is_x11()));
  fl_value_set_string_take(result, "waylandSession",
                           fl_value_new_bool(wayland_session()));
  fl_value_set_string_take(result, "onTopIgnored",
                           fl_value_new_bool(ignores_on_top()));
  fl_value_set_string_take(result, "layout",
                           fl_value_new_string(layout != nullptr ? layout : ""));
  fl_value_set_string_take(
      result, "mainView",
      fl_value_new_int(hub.main_view != nullptr ? fl_view_get_id(hub.main_view)
                                                : 0));
  g_free(layout);
  return result;
}

FlValue* open_player(FlValue* args) {
  if (hub.player != nullptr && hub.player_view != nullptr) {
    gtk_window_present(hub.player);
    return fl_value_new_int(fl_view_get_id(hub.player_view));
  }
  if (hub.main_view == nullptr) return fl_value_new_null();

  GtkWindow* window = GTK_WINDOW(gtk_window_new(GTK_WINDOW_TOPLEVEL));
  gtk_window_set_application(window, hub.app);
  gtk_window_set_title(window, kPlayerTitle);
  gtk_window_set_role(window, "player");
  GList* icons = gtk_window_get_icon_list(hub.main);
  if (icons != nullptr) {
    gtk_window_set_icon_list(window, icons);
    g_list_free(icons);
  }
  use_rgba(window);

  GdkGeometry geometry = {};
  geometry.min_width = kPlayerMinWidth;
  geometry.min_height = kPlayerMinHeight;
  gtk_window_set_geometry_hints(window, nullptr, &geometry, GDK_HINT_MIN_SIZE);
  gtk_window_set_default_size(
      window, static_cast<gint>(int_arg(args, "width", 360)),
      static_cast<gint>(int_arg(args, "height", 620)));
  if (is_x11()) {
    int64_t x = int_arg(args, "x", G_MININT64);
    int64_t y = int_arg(args, "y", G_MININT64);
    if (x != G_MININT64 && y != G_MININT64) {
      gtk_window_move(window, static_cast<gint>(x), static_cast<gint>(y));
    }
  }
  gtk_window_set_keep_above(window, bool_arg(args, "onTop", FALSE));

  FlView* view = fl_view_new_for_engine(fl_view_get_engine(hub.main_view));
  apply_frame(window, view);
  gtk_widget_show(GTK_WIDGET(view));
  gtk_container_add(GTK_CONTAINER(window), GTK_WIDGET(view));

  watch(window);
  g_signal_connect(window, "configure-event", G_CALLBACK(on_configure),
                   nullptr);
  g_signal_connect(window, "delete-event", G_CALLBACK(on_player_delete),
                   nullptr);
  g_signal_connect(window, "destroy", G_CALLBACK(on_player_destroy), nullptr);
  g_signal_connect(view, "first-frame", G_CALLBACK(on_first_frame), nullptr);

  hub.player = window;
  hub.player_view = view;
  gtk_widget_realize(GTK_WIDGET(view));
  return fl_value_new_int(fl_view_get_id(view));
}

void close_player() {
  if (hub.player == nullptr) return;
  GtkWidget* window = GTK_WIDGET(hub.player);
  hub.player = nullptr;
  hub.player_view = nullptr;
  gtk_widget_destroy(window);
}

void toggle_maximize(GtkWindow* window) {
  if (gtk_window_is_maximized(window)) {
    gtk_window_unmaximize(window);
  } else {
    gtk_window_maximize(window);
  }
}

void on_call(FlMethodChannel*, FlMethodCall* call, gpointer) {
  const gchar* method = fl_method_call_get_name(call);
  FlValue* args = fl_method_call_get_args(call);
  GtkWindow* window = window_of(args);
  g_autoptr(FlValue) result = nullptr;

  if (strcmp(method, "setup") == 0) {
    result = setup(args);
  } else if (strcmp(method, "startMove") == 0) {
    result = fl_value_new_bool(window != nullptr && start_move(window));
  } else if (strcmp(method, "startResize") == 0) {
    result = fl_value_new_bool(window != nullptr &&
                               start_resize(window, int_arg(args, "edge", -1)));
  } else if (strcmp(method, "windowMenu") == 0) {
    result = fl_value_new_bool(window != nullptr && window_menu(window));
  } else if (strcmp(method, "minimize") == 0) {
    if (window != nullptr) gtk_window_iconify(window);
  } else if (strcmp(method, "toggleMaximize") == 0) {
    if (window != nullptr) toggle_maximize(window);
  } else if (strcmp(method, "close") == 0) {
    if (window == hub.player) {
      tell("playerCloseRequested", fl_value_new_null());
    } else if (window != nullptr) {
      gtk_window_close(window);
    }
  } else if (strcmp(method, "openPlayer") == 0) {
    result = open_player(args);
  } else if (strcmp(method, "closePlayer") == 0) {
    close_player();
  } else if (strcmp(method, "focusPlayer") == 0) {
    if (hub.player != nullptr) gtk_window_present(hub.player);
  } else if (strcmp(method, "focusMain") == 0) {
    if (hub.main != nullptr) gtk_window_present(hub.main);
  } else if (strcmp(method, "setOnTop") == 0) {
    remember_on_top(bool_arg(args, "on", FALSE));
    if (hub.player != nullptr) {
      gtk_window_set_keep_above(hub.player, bool_arg(args, "on", FALSE));
    }
  } else {
    fl_method_call_respond_not_implemented(call, nullptr);
    return;
  }

  g_autoptr(FlMethodResponse) response =
      FL_METHOD_RESPONSE(fl_method_success_response_new(result));
  fl_method_call_respond(call, response, nullptr);
}

}

void window_hub_choose_backend() {
  const gchar* chosen = g_getenv("GDK_BACKEND");
  const gchar* x_display = g_getenv("DISPLAY");
  if (chosen != nullptr && chosen[0] != '\0' &&
      strstr(chosen, "x11") == nullptr && strcmp(chosen, "*") != 0) {
    return;
  }
  if (!wayland_session() || x_display == nullptr || x_display[0] == '\0' ||
      ignores_on_top()) {
    return;
  }
  g_autofree gchar* path = on_top_flag_path();
  if (g_file_test(path, G_FILE_TEST_EXISTS)) {
    gdk_set_allowed_backends("x11");
  }
}

gboolean window_hub_present() {
  if (hub.main == nullptr) return FALSE;
  gtk_window_present(hub.main);
  return TRUE;
}

void window_hub_prepare(GtkWindow* window) {
  use_rgba(window);
}

void window_hub_attach(GtkApplication* app, GtkWindow* window, FlView* view) {
  hub.app = app;
  hub.main = window;
  hub.main_view = view;
  hook_presses();
  watch(window);
  g_signal_connect(window, "destroy", G_CALLBACK(on_main_destroy), nullptr);

  FlEngine* engine = fl_view_get_engine(view);
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  hub.channel = fl_method_channel_new(fl_engine_get_binary_messenger(engine),
                                      kChannel, FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(hub.channel, on_call, nullptr,
                                            nullptr);
}
