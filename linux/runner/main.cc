#include "my_application.h"
#include "window_hub.h"

int main(int argc, char** argv) {
  window_hub_choose_backend();
  g_autoptr(MyApplication) app = my_application_new();
  return g_application_run(G_APPLICATION(app), argc, argv);
}
