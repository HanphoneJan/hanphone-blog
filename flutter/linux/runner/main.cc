#include "my_application.h"

int main(int argc, char** argv) {
  // Flutter/GTK 在部分 Wayland 会话下只创建进程、不出窗口（本机实测）；
  // 未显式指定时默认走 XWayland。需要试 Wayland：GDK_BACKEND=wayland。
  if (g_getenv("GDK_BACKEND") == nullptr) {
    g_setenv("GDK_BACKEND", "x11", TRUE);
  }
  g_autoptr(MyApplication) app = my_application_new();
  return g_application_run(G_APPLICATION(app), argc, argv);
}
