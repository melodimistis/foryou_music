#ifndef RUNNER_WINDOW_HUB_H_
#define RUNNER_WINDOW_HUB_H_

#include <flutter_linux/flutter_linux.h>
#include <gtk/gtk.h>

void window_hub_choose_backend();

gboolean window_hub_present();

void window_hub_prepare(GtkWindow* window);

void window_hub_attach(GtkApplication* app, GtkWindow* window, FlView* view);

#endif
