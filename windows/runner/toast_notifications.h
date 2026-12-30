/*
 * @Description: Windows 10/11 原生 WinRT Toast 通知，支持按智能体归组更新及多条堆叠点击跳转。
 */
#ifndef RUNNER_TOAST_NOTIFICATIONS_H_
#define RUNNER_TOAST_NOTIFICATIONS_H_

#include <windows.h>

#include <memory>
#include <string>
#include <vector>

class ToastNotificationHost {
 public:
  static constexpr const wchar_t* kAppUserModelId = L"LILYGO.LilygoBox";

  explicit ToastNotificationHost(HWND owner);
  ~ToastNotificationHost();

  bool Show(const std::string& title, const std::string& body,
            const std::string& tag);
  void Remove(const std::string& tag);
  std::vector<std::string> TakePendingClicks();

 private:
  struct State;
  std::shared_ptr<State> state_;
};

#endif
