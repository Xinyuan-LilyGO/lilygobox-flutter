#include "flutter_window.h"

#include <commctrl.h>
#include <dwmapi.h>
#include <ole2.h>
#include <optional>
#include <shellapi.h>
#include <atomic>
#include <functional>
#include <flutter/standard_method_codec.h>

#include "flutter/generated_plugin_registrant.h"
#include "single_instance.h"
#include "image_clipboard.h"
#include "window_messages.h"

namespace {

using namespace lilygobox::messages;

constexpr DWORD kDwmCornerPreference = 33;
constexpr DWORD kDwmCornerDefault = 0;
constexpr DWORD kDwmCornerDoNotRound = 1;
constexpr DWORD kDwmBorderColor = 34;
constexpr COLORREF kDwmBorderColorNone = 0xFFFFFFFE;

void ApplyTransparentComposition(HWND window, bool transparent) {
  if (!window) return;
  struct AccentPolicy {
    int state;
    int flags;
    int color;
    int animation;
  };
  struct CompositionData {
    int attribute;
    void* data;
    ULONG size;
  };
  using SetComposition = BOOL(WINAPI*)(HWND, CompositionData*);
  auto set_composition = reinterpret_cast<SetComposition>(GetProcAddress(
      GetModuleHandleW(L"user32.dll"), "SetWindowCompositionAttribute"));
  if (set_composition) {
    // 2 = ACCENT_ENABLE_TRANSPARENTGRADIENT, 0 = ACCENT_DISABLED
    AccentPolicy policy{transparent ? 2 : 0, transparent ? 2 : 0, 0, 0};
    CompositionData data{19, &policy, sizeof(policy)};
    set_composition(window, &data);
  }
}

void ApplyShadowPreference(HWND window, bool has_shadow) {
  if (!window) return;
  const DWMNCRENDERINGPOLICY policy =
      has_shadow ? DWMNCRP_ENABLED : DWMNCRP_DISABLED;
  DwmSetWindowAttribute(window, DWMWA_NCRENDERING_POLICY, &policy,
                        sizeof(policy));
  const MARGINS margins = has_shadow ? MARGINS{1, 1, 1, 1} : MARGINS{0, 0, 0, 0};
  DwmExtendFrameIntoClientArea(window, &margins);
}

int ScaleLogical(double logical, HWND window) {
  const UINT dpi = window ? GetDpiForWindow(window) : 96;
  const double scale = dpi > 0 ? static_cast<double>(dpi) / 96.0 : 1.0;
  return static_cast<int>(logical * scale + 0.5);
}

double ReadDoubleArg(const flutter::EncodableMap& map, const char* key,
                     double fallback = 0.0) {
  const auto it = map.find(flutter::EncodableValue(key));
  if (it == map.end()) return fallback;
  if (const auto* d = std::get_if<double>(&it->second)) return *d;
  if (const auto* i = std::get_if<int32_t>(&it->second)) return *i;
  if (const auto* i64 = std::get_if<int64_t>(&it->second)) {
    return static_cast<double>(*i64);
  }
  return fallback;
}

bool ReadBoolArg(const flutter::EncodableMap& map, const char* key,
                 bool fallback = false) {
  const auto it = map.find(flutter::EncodableValue(key));
  if (it == map.end()) return fallback;
  if (const auto* b = std::get_if<bool>(&it->second)) return *b;
  return fallback;
}

WPARAM ResizeEdgeToHitTest(const std::string& edge) {
  if (edge == "left") return HTLEFT;
  if (edge == "right") return HTRIGHT;
  if (edge == "top") return HTTOP;
  if (edge == "bottom") return HTBOTTOM;
  if (edge == "topLeft") return HTTOPLEFT;
  if (edge == "topRight") return HTTOPRIGHT;
  if (edge == "bottomLeft") return HTBOTTOMLEFT;
  if (edge == "bottomRight") return HTBOTTOMRIGHT;
  return HTNOWHERE;
}

bool IsSystemSnapped(HWND window) {
  using IsArranged = BOOL(WINAPI*)(HWND);
  const auto is_arranged = reinterpret_cast<IsArranged>(
      GetProcAddress(GetModuleHandleW(L"user32.dll"), "IsWindowArranged"));
  return is_arranged != nullptr && is_arranged(window) != FALSE;
}

void ApplySquareWindowRegion(HWND window) {
  if (!window || IsIconic(window)) return;
  RECT rect{};
  if (!GetWindowRect(window, &rect)) return;
  const int width = rect.right - rect.left;
  const int height = rect.bottom - rect.top;
  if (width <= 0 || height <= 0) return;
  HRGN region = CreateRectRgn(0, 0, width, height);
  if (region != nullptr && SetWindowRgn(window, region, TRUE) == 0) {
    DeleteObject(region);
  }
}

void SyncSnappedFrame(HWND window, bool opaque) {
  if (!window) return;
  const DWORD corner = opaque ? kDwmCornerDoNotRound : kDwmCornerDefault;
  DwmSetWindowAttribute(window, kDwmCornerPreference, &corner, sizeof(corner));
  // Windows 11 DWM 在重复设置 NCRP=2 或贴靠窗口缩放后可能丢失原生阴影；
  // 先重置为 DISABLED 再切回 ENABLED + 1px 底部扩展边距，保证四边阴影稳定生效。
  const bool native_shadow = opaque && !IsZoomed(window);
  const DWMNCRENDERINGPOLICY disabled = DWMNCRP_DISABLED;
  const MARGINS zero_margins{0, 0, 0, 0};
  DwmSetWindowAttribute(window, DWMWA_NCRENDERING_POLICY, &disabled,
                        sizeof(disabled));
  DwmExtendFrameIntoClientArea(window, &zero_margins);
  // DWMNCRP_DISABLED 下 Windows 11 会给 WS_CAPTION 窗口自动附加 4px 圆角区域，
  // 覆盖为与窗口等大的矩形区域，避免四角被裁切。
  ApplySquareWindowRegion(window);
  if (native_shadow) {
    const DWMNCRENDERINGPOLICY enabled = DWMNCRP_ENABLED;
    const MARGINS shadow_margins{0, 0, 0, 1};
    DwmSetWindowAttribute(window, DWMWA_NCRENDERING_POLICY, &enabled,
                          sizeof(enabled));
    DwmExtendFrameIntoClientArea(window, &shadow_margins);
  }
  SetWindowPos(window, nullptr, 0, 0, 0, 0,
               SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_NOOWNERZORDER |
                   SWP_NOACTIVATE | SWP_FRAMECHANGED);
}

class FileDropTarget final : public IDropTarget {
 public:
  using HoverCallback = std::function<void(bool, double, double)>;
  using DropCallback = std::function<void(flutter::EncodableList)>;

  FileDropTarget(HWND target_hwnd, HoverCallback on_hover, DropCallback on_drop)
      : target_hwnd_(target_hwnd),
        on_hover_(std::move(on_hover)),
        on_drop_(std::move(on_drop)) {}

  ULONG STDMETHODCALLTYPE AddRef() override { return ++ref_count_; }

  ULONG STDMETHODCALLTYPE Release() override {
    const ULONG next = --ref_count_;
    if (next == 0) delete this;
    return next;
  }

  HRESULT STDMETHODCALLTYPE QueryInterface(REFIID riid, void** object) override {
    if (object == nullptr) return E_POINTER;
    if (riid == IID_IUnknown || riid == IID_IDropTarget) {
      *object = static_cast<IDropTarget*>(this);
      AddRef();
      return S_OK;
    }
    *object = nullptr;
    return E_NOINTERFACE;
  }

  HRESULT STDMETHODCALLTYPE DragEnter(IDataObject* data, DWORD, POINTL pt,
                                      DWORD* effect) override {
    FORMATETC fmt{CF_HDROP, nullptr, DVASPECT_CONTENT, -1, TYMED_HGLOBAL};
    has_files_ = data != nullptr && data->QueryGetData(&fmt) == S_OK;
    if (effect != nullptr) {
      *effect = has_files_ ? DROPEFFECT_COPY : DROPEFFECT_NONE;
    }
    if (has_files_) NotifyHover(true, pt);
    return S_OK;
  }

  HRESULT STDMETHODCALLTYPE DragOver(DWORD, POINTL pt, DWORD* effect) override {
    if (effect != nullptr) {
      *effect = has_files_ ? DROPEFFECT_COPY : DROPEFFECT_NONE;
    }
    if (has_files_) NotifyHover(true, pt);
    return S_OK;
  }

  HRESULT STDMETHODCALLTYPE DragLeave() override {
    has_files_ = false;
    if (on_hover_) on_hover_(false, 0.0, 0.0);
    return S_OK;
  }

  HRESULT STDMETHODCALLTYPE Drop(IDataObject* data, DWORD, POINTL,
                                 DWORD* effect) override {
    const bool accepted = has_files_ && data != nullptr;
    has_files_ = false;
    flutter::EncodableList paths;
    if (accepted) {
      FORMATETC fmt{CF_HDROP, nullptr, DVASPECT_CONTENT, -1, TYMED_HGLOBAL};
      STGMEDIUM medium{};
      if (SUCCEEDED(data->GetData(&fmt, &medium))) {
        const auto drop = static_cast<HDROP>(GlobalLock(medium.hGlobal));
        if (drop != nullptr) {
          const UINT count = DragQueryFileW(drop, 0xFFFFFFFF, nullptr, 0);
          paths.reserve(count);
          for (UINT i = 0; i < count; ++i) {
            const UINT length = DragQueryFileW(drop, i, nullptr, 0);
            if (length == 0) continue;
            std::wstring wide(length + 1, L'\0');
            const UINT copied = DragQueryFileW(drop, i, wide.data(), length + 1);
            if (copied == 0) continue;
            wide.resize(copied);
            const int utf8_len = WideCharToMultiByte(
                CP_UTF8, 0, wide.data(), static_cast<int>(wide.size()),
                nullptr, 0, nullptr, nullptr);
            if (utf8_len <= 0) continue;
            std::string utf8(utf8_len, '\0');
            WideCharToMultiByte(
                CP_UTF8, 0, wide.data(), static_cast<int>(wide.size()),
                utf8.data(), utf8_len, nullptr, nullptr);
            paths.emplace_back(utf8);
          }
          GlobalUnlock(medium.hGlobal);
        }
        ReleaseStgMedium(&medium);
      }
    }
    if (effect != nullptr) {
      *effect = paths.empty() ? DROPEFFECT_NONE : DROPEFFECT_COPY;
    }
    if (!paths.empty() && on_drop_) {
      on_drop_(std::move(paths));
    } else if (on_hover_) {
      on_hover_(false, 0.0, 0.0);
    }
    return S_OK;
  }

 private:
  void NotifyHover(bool active, POINTL pt) const {
    if (!on_hover_ || !IsWindow(target_hwnd_)) return;
    POINT client{pt.x, pt.y};
    ScreenToClient(target_hwnd_, &client);
    on_hover_(active, static_cast<double>(client.x),
              static_cast<double>(client.y));
  }

  HWND target_hwnd_ = nullptr;
  HoverCallback on_hover_;
  DropCallback on_drop_;
  std::atomic<ULONG> ref_count_{1};
  bool has_files_ = false;
};

}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  destroying_ = false;
  cleanup_done_ = false;
  close_after_reader_ = false;
  destroy_after_reader_ = false;
  startup_show_pending_ = true;
  const BOOL cloak = TRUE;
  startup_cloaked_ = SUCCEEDED(DwmSetWindowAttribute(
      GetHandle(), DWMWA_CLOAK, &cloak, sizeof(cloak)));
  DwmSetWindowAttribute(GetHandle(), kDwmBorderColor, &kDwmBorderColorNone,
                        sizeof(kDwmBorderColorNone));
  layout_notification_pending_ = false;
  interactive_move_ = false;
  interactive_resize_ = false;
  snapped_before_interaction_ = false;

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  ble_provisioning_ = std::make_unique<BleProvisioning>(
      GetHandle(), flutter_controller_->engine()->messenger());
  reader_channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      flutter_controller_->engine()->messenger(), "lilygobox/reader_mode",
      &flutter::StandardMethodCodec::GetInstance());
  reader_channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    const auto* args = std::get_if<flutter::EncodableList>(call.arguments());
    if (call.method_name() == "start" && args && args->size() == 4) {
      const auto* session = std::get_if<int32_t>(&(*args)[0]);
      const auto* horizontal = std::get_if<bool>(&(*args)[1]);
      const auto* anchor_x = std::get_if<int32_t>(&(*args)[2]);
      const auto* anchor_y = std::get_if<int32_t>(&(*args)[3]);
      const bool accepted = session && horizontal && anchor_x && anchor_y &&
          reader_mode_.Start(GetHandle(), flutter_controller_->view()->GetNativeWindow(),
                             *session, *horizontal, {*anchor_x, *anchor_y});
      result->Success(flutter::EncodableValue(accepted));
    } else if (const auto* session = std::get_if<int32_t>(call.arguments())) {
      if (call.method_name() == "take" && reader_mode_.active(*session)) {
        result->Success(flutter::EncodableValue(reader_mode_.Take()));
      } else if (call.method_name() == "stop") {
        reader_mode_.Stop(*session);
        result->Success();
      } else {
        result->Success();
      }
    } else {
      result->NotImplemented();
    }
  });
  // runner 拥有主 HWND，直接同步激活状态，不依赖包装窗口的全局焦点事件。
  focus_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "lilygobox/window_focus",
          &flutter::StandardMethodCodec::GetInstance());
  focus_channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    if (call.method_name() == "isPhysicalShiftDown") {
      result->Success(flutter::EncodableValue(GetAsyncKeyState(VK_SHIFT) < 0));
      return;
    } else if (call.method_name() == "physicalModifiers") {
      result->Success(flutter::EncodableValue(flutter::EncodableMap{
          {flutter::EncodableValue("control"),
           flutter::EncodableValue(GetAsyncKeyState(VK_CONTROL) < 0)},
          {flutter::EncodableValue("shift"),
           flutter::EncodableValue(GetAsyncKeyState(VK_SHIFT) < 0)},
          {flutter::EncodableValue("alt"),
           flutter::EncodableValue(GetAsyncKeyState(VK_MENU) < 0)},
          {flutter::EncodableValue("meta"),
           flutter::EncodableValue(GetAsyncKeyState(VK_LWIN) < 0 ||
                                   GetAsyncKeyState(VK_RWIN) < 0)},
      }));
      return;
    } else if (call.method_name() == "focus") {
      SetForegroundWindow(GetHandle());
      if (GetForegroundWindow() == GetHandle()) {
        SetFocus(flutter_controller_->view()->GetNativeWindow());
      }
      // 已处于前台时不会再收到 WM_ACTIVATE，也要校正启动阶段的界面状态。
      focus_channel_->InvokeMethod("focusChanged",
          std::make_unique<flutter::EncodableValue>(
              GetForegroundWindow() == GetHandle()));
    } else if (call.method_name() != "isFocused") {
      result->NotImplemented();
      return;
    }
    result->Success(flutter::EncodableValue(
        GetForegroundWindow() == GetHandle()));
  });
  image_clipboard_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "lilygobox/image_clipboard",
          &flutter::StandardMethodCodec::GetInstance());
  image_clipboard_channel_->SetMethodCallHandler(
      [this](const auto& call, auto result) {
        if (call.method_name() == "readImage") {
          ReadClipboardImage(GetHandle(), std::move(result));
        } else if (call.method_name() == "writeImage") {
          WriteClipboardImage(GetHandle(), call.arguments(), std::move(result));
        } else {
          result->NotImplemented();
        }
      });
  layout_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "lilygobox/window_layout",
          &flutter::StandardMethodCodec::GetInstance());
  layout_channel_->SetMethodCallHandler(
      [this](const auto& call, auto result) {
        if (call.method_name() == "getWindowHandle") {
          // Dart 热重启前后，此 HWND 始终由 runner 持有，不应依赖
          // 仅作用于调用线程的 GetActiveWindow()。
          result->Success(flutter::EncodableValue(
              static_cast<int64_t>(reinterpret_cast<intptr_t>(GetHandle()))));
          return;
        }
        if (call.method_name() == "toggleMaximize") {
          // Windows 执行窗口动画或调整大小时，避免 nativeapi 的
          // ShowWindow 调用同步阻塞 Dart isolate。
          if (PostMessageW(GetHandle(), kToggleMaximizeMessage, 0, 0)) {
            result->Success();
          } else {
            result->Error("window_action_failed", "Unable to queue window action");
          }
          return;
        }
        if (call.method_name() == "syncFrame") {
          const auto* opaque = std::get_if<bool>(call.arguments());
          if (!opaque) {
            result->Error("invalid_args", "Expected bool for syncFrame");
            return;
          }
          const HWND hwnd = GetHandle();
          const bool zoomed = IsZoomed(hwnd) != FALSE;
          if (!*opaque) {
            snapped_shadow_synced_ = false;
            pending_shadow_refresh_ = false;
            SyncSnappedFrame(hwnd, false);
          } else if (zoomed) {
            snapped_shadow_synced_ = false;
            pending_shadow_refresh_ = false;
            SyncSnappedFrame(hwnd, true);
          } else if (!snapped_shadow_synced_ || pending_shadow_refresh_) {
            pending_shadow_refresh_ = false;
            SyncSnappedFrame(hwnd, true);
            snapped_shadow_synced_ = true;
          }
          result->Success();
          return;
        }
        if (call.method_name() != "isSnapped") {
          result->NotImplemented();
          return;
        }
        // 直接读取系统贴靠状态，避免用坐标猜测而误判普通靠边窗口。
        result->Success(flutter::EncodableValue(
            interactive_move_
                ? interactive_resize_ && snapped_before_interaction_
                : IsSystemSnapped(GetHandle())));
      });
  window_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "lilygobox/window",
          &flutter::StandardMethodCodec::GetInstance());
  window_channel_->SetMethodCallHandler(
      [this](const auto& call, auto result) {
        const HWND hwnd = GetHandle();
        if (!hwnd) {
          result->Error("window_unavailable", "Window handle is null");
          return;
        }
        const auto& method = call.method_name();
        if (method == "getState") {
          flutter::EncodableMap state{
              {flutter::EncodableValue("isMaximized"),
               flutter::EncodableValue(IsZoomed(hwnd) != FALSE)},
              {flutter::EncodableValue("isMinimized"),
               flutter::EncodableValue(IsIconic(hwnd) != FALSE)},
              {flutter::EncodableValue("isFocused"),
               flutter::EncodableValue(GetForegroundWindow() == hwnd)},
              {flutter::EncodableValue("isVisible"),
               flutter::EncodableValue(IsWindowVisible(hwnd) != FALSE)},
              {flutter::EncodableValue("hasShadow"),
               flutter::EncodableValue(has_shadow_)},
          };
          result->Success(flutter::EncodableValue(std::move(state)));
          return;
        }
        if (method == "configure") {
          const auto* args = call.arguments()
              ? std::get_if<flutter::EncodableMap>(call.arguments())
              : nullptr;
          if (!args) {
            result->Error("invalid_args", "Expected configuration map");
            return;
          }
          const double width = ReadDoubleArg(*args, "width", 1280);
          const double height = ReadDoubleArg(*args, "height", 850);
          min_width_logical_ =
              static_cast<int>(ReadDoubleArg(*args, "minimumWidth", 0));
          min_height_logical_ =
              static_cast<int>(ReadDoubleArg(*args, "minimumHeight", 0));
          frameless_ = ReadBoolArg(*args, "frameless", true);
          has_shadow_ = ReadBoolArg(*args, "hasShadow", false);
          const bool transparent = ReadBoolArg(*args, "transparent", true);
          const bool visible_in_taskbar =
              ReadBoolArg(*args, "visibleInTaskbar", true);
          const bool center = ReadBoolArg(*args, "center", true);

          LONG_PTR ex_style = GetWindowLongPtrW(hwnd, GWL_EXSTYLE);
          if (visible_in_taskbar) {
            ex_style = (ex_style | WS_EX_APPWINDOW) & ~WS_EX_TOOLWINDOW;
          } else {
            ex_style = (ex_style | WS_EX_TOOLWINDOW) & ~WS_EX_APPWINDOW;
          }
          SetWindowLongPtrW(hwnd, GWL_EXSTYLE, ex_style);

          // 保留 WS_CAPTION 以支持 Windows 贴靠与最小化动画，标题栏由 WM_NCCALCSIZE 移除。
          LONG_PTR style = GetWindowLongPtrW(hwnd, GWL_STYLE);
          style |= WS_CAPTION | WS_THICKFRAME | WS_MINIMIZEBOX |
                   WS_MAXIMIZEBOX | WS_SYSMENU | WS_CLIPCHILDREN;
          SetWindowLongPtrW(hwnd, GWL_STYLE, style);

          ApplyShadowPreference(hwnd, has_shadow_);
          DwmSetWindowAttribute(hwnd, kDwmBorderColor, &kDwmBorderColorNone,
                                sizeof(kDwmBorderColorNone));
          ApplyTransparentComposition(hwnd, transparent);

          const int px_w = ScaleLogical(width, hwnd);
          const int px_h = ScaleLogical(height, hwnd);
          int px_x = 0;
          int px_y = 0;
          UINT pos_flags = SWP_NOZORDER | SWP_NOACTIVATE | SWP_FRAMECHANGED;
          if (center) {
            MONITORINFO mi{sizeof(MONITORINFO)};
            GetMonitorInfoW(
                MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST), &mi);
            px_x = mi.rcWork.left +
                   ((mi.rcWork.right - mi.rcWork.left) - px_w) / 2;
            px_y = mi.rcWork.top +
                   ((mi.rcWork.bottom - mi.rcWork.top) - px_h) / 2;
          } else {
            pos_flags |= SWP_NOMOVE;
          }
          SetWindowPos(hwnd, nullptr, px_x, px_y, px_w, px_h, pos_flags);
          if (frameless_) ApplySquareWindowRegion(hwnd);
          intercept_close_ = true;
          allow_native_close_ = false;
          was_maximized_ = IsZoomed(hwnd) != FALSE;
          was_minimized_ = IsIconic(hwnd) != FALSE;
          result->Success();
          return;
        }
        if (method == "setBackgroundColor") {
          const auto* argb = std::get_if<int32_t>(call.arguments());
          const auto* argb64 = std::get_if<int64_t>(call.arguments());
          const uint32_t color = argb
              ? static_cast<uint32_t>(*argb)
              : (argb64 ? static_cast<uint32_t>(*argb64) : 0xFF000000u);
          const uint32_t alpha = (color >> 24) & 0xFFu;
          ApplyTransparentComposition(hwnd, alpha == 0);
          result->Success();
          return;
        }
        if (method == "setInterceptClose") {
          if (const auto* enabled = std::get_if<bool>(call.arguments())) {
            intercept_close_ = *enabled;
          }
          result->Success();
          return;
        }
        if (method == "show") {
          if (IsIconic(hwnd)) {
            ShowWindow(hwnd, SW_RESTORE);
          } else {
            ShowWindow(hwnd, SW_SHOW);
          }
          result->Success();
          return;
        }
        if (method == "focus") {
          SetForegroundWindow(hwnd);
          if (flutter_controller_ && flutter_controller_->view() &&
              GetForegroundWindow() == hwnd) {
            SetFocus(flutter_controller_->view()->GetNativeWindow());
          }
          result->Success();
          return;
        }
        if (method == "minimize") {
          PostMessageW(hwnd, kWindowActionMessage, 1, 0);
          result->Success();
          return;
        }
        if (method == "maximize") {
          PostMessageW(hwnd, kWindowActionMessage, 2, 0);
          result->Success();
          return;
        }
        if (method == "unmaximize" || method == "restore") {
          PostMessageW(hwnd, kWindowActionMessage, 3, 0);
          result->Success();
          return;
        }
        if (method == "close") {
          allow_native_close_ = true;
          PostMessageW(hwnd, WM_CLOSE, 0, 0);
          result->Success(flutter::EncodableValue(true));
          return;
        }
        if (method == "startDragging") {
          ReleaseCapture();
          SendMessageW(hwnd, WM_NCLBUTTONDOWN, HTCAPTION, 0);
          result->Success();
          return;
        }
        if (method == "startResizing") {
          const auto* edge = std::get_if<std::string>(call.arguments());
          const WPARAM hit = edge ? ResizeEdgeToHitTest(*edge) : HTNOWHERE;
          if (hit != HTNOWHERE) {
            ReleaseCapture();
            SendMessageW(hwnd, WM_NCLBUTTONDOWN, hit, 0);
          }
          result->Success();
          return;
        }
        result->NotImplemented();
      });
  tray_ = std::make_unique<TrayIcon>(GetHandle(), flutter_controller_->engine()->messenger(), project_);
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  const HWND owner = GetHandle();
  flutter_controller_->engine()->SetNextFrameCallback([owner]() {
    // 只把首帧通知投递回窗口线程，避免异步回调持有已销毁的 FlutterWindow。
    if (IsWindow(owner)) PostMessageW(owner, kShowAfterFirstFrame, 0, 0);
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  if (startup_cloaked_) ShowWindow(owner, SW_SHOWNOACTIVATE);

  SetPropW(GetHandle(), lilygobox::kWindowMarker,
           reinterpret_cast<HANDLE>(1));
  if (flutter_controller_ && flutter_controller_->view()) {
    const HWND view_hwnd = flutter_controller_->view()->GetNativeWindow();
    OleInitialize(nullptr);
    auto* target = new FileDropTarget(
        view_hwnd,
        [this](bool active, double x, double y) {
          if (!image_clipboard_channel_) return;
          image_clipboard_channel_->InvokeMethod(
              "dragHover",
              std::make_unique<flutter::EncodableValue>(flutter::EncodableList{
                  flutter::EncodableValue(active),
                  flutter::EncodableValue(x),
                  flutter::EncodableValue(y),
              }));
        },
        [this](flutter::EncodableList paths) {
          if (!image_clipboard_channel_) return;
          image_clipboard_channel_->InvokeMethod(
              "filesDropped",
              std::make_unique<flutter::EncodableValue>(std::move(paths)));
        });
    if (SUCCEEDED(RegisterDragDrop(view_hwnd, target))) {
      drop_target_hwnd_ = view_hwnd;
    }
    target->Release();
  }

  return true;
}

void FlutterWindow::OnDestroy() {
  if (cleanup_done_) return;
  destroying_ = true;
  if (reader_mode_.running()) {
    destroy_after_reader_ = true;
    reader_mode_.Stop(0);
    return;
  }
  reader_mode_.Stop(0);
  CleanupAfterReader();
}

void FlutterWindow::CleanupAfterReader() {
  if (cleanup_done_) return;
  cleanup_done_ = true;
  reader_channel_.reset();
  if (drop_target_hwnd_ != nullptr) {
    RevokeDragDrop(drop_target_hwnd_);
    drop_target_hwnd_ = nullptr;
  }
  RemovePropW(GetHandle(), lilygobox::kWindowMarker);
  tray_.reset();
  focus_channel_.reset();
  window_channel_.reset();
  layout_channel_.reset();
  image_clipboard_channel_.reset();
  ble_provisioning_.reset();
  flutter_controller_.reset();
  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  if (message == kBleDispatch) {
    if (ble_provisioning_) ble_provisioning_->Dispatch();
    return 0;
  }
  if (message == kBeginReaderMode) {
    reader_mode_.Run(static_cast<int>(wparam));
    if (destroy_after_reader_) {
      destroy_after_reader_ = false;
      CleanupAfterReader();
    } else if (close_after_reader_) {
      close_after_reader_ = false;
      PostMessageW(hwnd, WM_CLOSE, 0, 0);
    }
    return 0;
  }
  if (message == kShowAfterFirstFrame) {
    if (startup_show_pending_ && !destroying_ && GetHandle() == hwnd &&
        flutter_controller_ && flutter_controller_->view()) {
      startup_show_pending_ = false;
      // 首帧到达时窗口才真正显示，显示后再激活，确保启动窗口取得前台焦点。
      if (startup_cloaked_) {
        const BOOL cloak = FALSE;
        DwmSetWindowAttribute(hwnd, DWMWA_CLOAK, &cloak, sizeof(cloak));
        startup_cloaked_ = false;
      }
      if (!IsWindowVisible(hwnd)) Show();
      SetForegroundWindow(hwnd);
      SetFocus(flutter_controller_->view()->GetNativeWindow());
    }
    return 0;
  }
  // Let Win32Window clear its handle and post the quit message even when a
  // prior Destroy() call already marked the object as tearing down.
  if (message == WM_DESTROY) {
    return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
  }
  // WM_NCDESTROY is delivered after WM_DESTROY.  Keep the Flutter controller
  // alive until the message loop has unwound, but never forward teardown
  // messages to an engine whose native view is already being destroyed.
  if (destroying_) return DefWindowProcW(hwnd, message, wparam, lparam);
  if (message == WM_CLOSE &&
      (reader_mode_.running() || reader_mode_.hasSession())) {
    close_after_reader_ = true;
    reader_mode_.Stop(0);
    return 0;
  }
  if (message == WM_CLOSE && intercept_close_ && !allow_native_close_ &&
      window_channel_) {
    window_channel_->InvokeMethod(
        "windowEvent",
        std::make_unique<flutter::EncodableValue>(flutter::EncodableMap{
            {flutter::EncodableValue("type"),
             flutter::EncodableValue("closeRequested")},
        }));
    return 0;
  }
  if (message == WM_NCCALCSIZE && frameless_ && wparam == TRUE) {
    if (IsZoomed(hwnd)) {
      auto* params = reinterpret_cast<NCCALCSIZE_PARAMS*>(lparam);
      MONITORINFO mi{sizeof(MONITORINFO)};
      if (GetMonitorInfoW(MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST),
                          &mi)) {
        params->rgrc[0] = mi.rcWork;
      }
    }
    return 0;
  }
  if (message == WM_GETMINMAXINFO &&
      (min_width_logical_ > 0 || min_height_logical_ > 0)) {
    auto* info = reinterpret_cast<MINMAXINFO*>(lparam);
    if (min_width_logical_ > 0) {
      info->ptMinTrackSize.x = ScaleLogical(min_width_logical_, hwnd);
    }
    if (min_height_logical_ > 0) {
      info->ptMinTrackSize.y = ScaleLogical(min_height_logical_, hwnd);
    }
    return 0;
  }
  if (message == WM_NCHITTEST && frameless_ && !IsSystemSnapped(hwnd)) {
    // 非贴靠状态由 Flutter 的 WindowResizeOverlay 接管 10px 阴影内侧的缩放热区。
    const LRESULT hit = Win32Window::MessageHandler(hwnd, message, wparam, lparam);
    if (hit >= HTSIZEFIRST && hit <= HTSIZELAST) {
      return HTCLIENT;
    }
    return hit;
  }
  if (message == kWindowActionMessage) {
    switch (wparam) {
      case 1:
        ShowWindow(hwnd, SW_MINIMIZE);
        break;
      case 2:
        ShowWindow(hwnd, SW_MAXIMIZE);
        break;
      case 3:
        ShowWindow(hwnd, SW_RESTORE);
        break;
    }
    return 0;
  }
  if ((message == WM_ACTIVATE && LOWORD(wparam) == WA_INACTIVE) ||
      message == WM_CLOSE || message == WM_CANCELMODE) {
    reader_mode_.Stop(0);
  }
  if (message == WM_ACTIVATE) {
    const bool focused = LOWORD(wparam) != WA_INACTIVE;
    if (focus_channel_) {
      focus_channel_->InvokeMethod(
          "focusChanged", std::make_unique<flutter::EncodableValue>(focused));
    }
    if (window_channel_) {
      window_channel_->InvokeMethod(
          "windowEvent",
          std::make_unique<flutter::EncodableValue>(flutter::EncodableMap{
              {flutter::EncodableValue("type"),
               flutter::EncodableValue(focused ? "focused" : "blurred")},
          }));
    }
    // WM_NCACTIVATE 返回 TRUE 会跳过 DWM 默认阴影刷新，切换焦点后仅刷新一次贴靠阴影。
    if (frameless_ && IsSystemSnapped(hwnd) && !IsZoomed(hwnd)) {
      pending_shadow_refresh_ = true;
      if (!layout_notification_pending_) {
        layout_notification_pending_ =
            PostMessageW(hwnd, kLayoutChangedMessage, 0, 0) != FALSE;
      }
    }
  }
  // IFileDialog 会禁用所属窗口，禁用时即使 lParam=-1，DefWindowProc
  // 仍可能在 WM_NCACTIVATE 时绘制经典标题栏，而本应用使用全自定义边框。
  // 保留 WS_CAPTION 以支持 Windows 贴靠，但不让系统绘制标题栏。
  if (message == WM_NCACTIVATE) return TRUE;
  if (message == WM_NCPAINT || message == 0x00AE || message == 0x00AF) return 0;

  // 拖动中的贴靠预览保留普通外框，松开鼠标提交贴靠后再切换铺满外观。
  if (message == WM_ENTERSIZEMOVE) {
    interactive_move_ = true;
    snapped_before_interaction_ = IsSystemSnapped(hwnd);
    // 尚未收到移动或缩放消息时保留原外观，避免仅按住边缘就闪回圆角。
    interactive_resize_ = true;
  } else if (message == WM_MOVING) {
    interactive_resize_ = false;
  } else if (message == WM_SIZING) {
    interactive_resize_ = true;
  } else if (message == WM_EXITSIZEMOVE) {
    interactive_move_ = false;
    interactive_resize_ = false;
    if (frameless_ && IsSystemSnapped(hwnd) && !IsZoomed(hwnd)) {
      if (!snapped_shadow_synced_ || pending_shadow_refresh_) {
        pending_shadow_refresh_ = false;
        SyncSnappedFrame(hwnd, true);
        snapped_shadow_synced_ = true;
      }
    } else {
      snapped_shadow_synced_ = false;
      pending_shadow_refresh_ = false;
    }
  }
  if (message == kToggleMaximizeMessage) {
    // 每个排队操作执行时读取实际状态，确保快速点击时仍能正确切换。
    ShowWindow(hwnd, IsZoomed(hwnd) ? SW_RESTORE : SW_MAXIMIZE);
    return 0;
  }
  if (message == WM_SIZE && wparam != SIZE_MINIMIZED && frameless_) {
    ApplySquareWindowRegion(hwnd);
  }
  if (window_channel_ && message == WM_SIZE) {
    const bool is_max = wparam == SIZE_MAXIMIZED;
    const bool is_min = wparam == SIZE_MINIMIZED;
    if (is_max && !was_maximized_) {
      was_maximized_ = true;
      was_minimized_ = false;
      window_channel_->InvokeMethod(
          "windowEvent",
          std::make_unique<flutter::EncodableValue>(flutter::EncodableMap{
              {flutter::EncodableValue("type"),
               flutter::EncodableValue("maximized")},
              {flutter::EncodableValue("isMaximized"),
               flutter::EncodableValue(true)},
              {flutter::EncodableValue("isMinimized"),
               flutter::EncodableValue(false)},
          }));
    } else if (wparam == SIZE_RESTORED && (was_maximized_ || was_minimized_)) {
      was_maximized_ = IsZoomed(hwnd) != FALSE;
      was_minimized_ = false;
      window_channel_->InvokeMethod(
          "windowEvent",
          std::make_unique<flutter::EncodableValue>(flutter::EncodableMap{
              {flutter::EncodableValue("type"),
               flutter::EncodableValue("restored")},
              {flutter::EncodableValue("isMaximized"),
               flutter::EncodableValue(was_maximized_)},
              {flutter::EncodableValue("isMinimized"),
               flutter::EncodableValue(false)},
          }));
    } else if (is_min) {
      was_minimized_ = true;
    } else {
      window_channel_->InvokeMethod(
          "windowEvent",
          std::make_unique<flutter::EncodableValue>(flutter::EncodableMap{
              {flutter::EncodableValue("type"),
               flutter::EncodableValue("resized")},
              {flutter::EncodableValue("isMaximized"),
               flutter::EncodableValue(IsZoomed(hwnd) != FALSE)},
          }));
    }
  }
  if (window_channel_ && message == WM_MOVE) {
    window_channel_->InvokeMethod(
        "windowEvent",
        std::make_unique<flutter::EncodableValue>(flutter::EncodableMap{
            {flutter::EncodableValue("type"),
             flutter::EncodableValue("moved")},
        }));
  }
  // 贴靠状态在最后一次移动或尺寸通知后才提交，因此在下一轮消息中
  // 读取并通知 Flutter，即使之后没有再次触发尺寸变化。
  if (message == kLayoutChangedMessage) {
    layout_notification_pending_ = false;
    const bool snapped = interactive_move_
                             ? interactive_resize_ && snapped_before_interaction_
                             : IsSystemSnapped(hwnd);
    const bool zoomed = IsZoomed(hwnd) != FALSE;
    if (frameless_ && snapped && !zoomed) {
      // 仅在首次进入贴靠态或焦点切换后重刷 DWM 阴影，避免移动/缩放每帧闪烁。
      if (!snapped_shadow_synced_ || pending_shadow_refresh_) {
        pending_shadow_refresh_ = false;
        SyncSnappedFrame(hwnd, true);
        snapped_shadow_synced_ = true;
      }
    } else {
      snapped_shadow_synced_ = false;
      pending_shadow_refresh_ = false;
    }
    if (layout_channel_) {
      layout_channel_->InvokeMethod(
          "layoutChanged", std::make_unique<flutter::EncodableValue>(snapped));
    }
    return 0;
  }
  if (layout_channel_ && !layout_notification_pending_ &&
      (message == WM_EXITSIZEMOVE || message == WM_SIZE ||
       message == WM_MOVE)) {
    layout_notification_pending_ =
        PostMessageW(hwnd, kLayoutChangedMessage, 0, 0) != FALSE;
  }
  // 已有窗口响应重复启动：从托盘显示或恢复最小化，并保留最大化状态。
  if (message == lilygobox::ActivateWindowMessage()) {
    if (startup_show_pending_) return 0;
    ShowWindow(hwnd, IsIconic(hwnd) ? SW_RESTORE : SW_SHOW);
    SetForegroundWindow(hwnd);
    return 0;
  }
  // 安装器或卸载器请求安全退出：经由托盘同款退出通道完成保存与清理，不强杀进程。
  if (message == lilygobox::ExitApplicationMessage()) {
    if (!destroying_ && tray_) tray_->RequestExit();
    return 0;
  }
  if (tray_ && tray_->HandleMessage(message, wparam, lparam)) return 0;
  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      if (flutter_controller_) flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
