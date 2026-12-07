#ifndef RUNNER_SMTC_CONTROLLER_H_
#define RUNNER_SMTC_CONTROLLER_H_

#include <windows.h>
#include <wrl/client.h>
#include <windows.media.h>

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>

#include <atomic>
#include <memory>
#include <string>

/// Pure-WRL Windows SystemMediaTransportControls (SMTC) bridge for Omnibili.
///
/// Compiles cleanly under `/W4 /WX` with `_HAS_EXCEPTIONS=0`.
class SmtcController {
 public:
  static constexpr UINT kSmtcActionMessage = WM_APP + 0x42;

  SmtcController() = default;
  ~SmtcController();

  SmtcController(const SmtcController&) = delete;
  SmtcController& operator=(const SmtcController&) = delete;

  bool Initialize(HWND hwnd, flutter::BinaryMessenger* messenger);
  void HandleWindowMessage(WPARAM wparam);
  void Shutdown();

 private:
  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  void UpdateMetadata(const flutter::EncodableMap& args);
  void UpdatePlaybackStatus(bool is_playing);
  void ClearMetadata();

  HWND hwnd_ = nullptr;
  std::atomic<bool> shutting_down_{false};
  Microsoft::WRL::ComPtr<ABI::Windows::Media::ISystemMediaTransportControls>
      smtc_;
  EventRegistrationToken button_token_{};
  bool has_button_token_ = false;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
};

#endif  // RUNNER_SMTC_CONTROLLER_H_
