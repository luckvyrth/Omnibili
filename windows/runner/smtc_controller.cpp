#include "smtc_controller.h"

#include <SystemMediaTransportControlsInterop.h>
#include <roapi.h>
#include <wrl/event.h>
#include <wrl/wrappers/corewrappers.h>

#include <flutter/standard_method_codec.h>

namespace {

using ABI::Windows::Foundation::ITypedEventHandler;
using ABI::Windows::Media::IMusicDisplayProperties;
using ABI::Windows::Media::ISystemMediaTransportControls;
using ABI::Windows::Media::ISystemMediaTransportControlsButtonPressedEventArgs;
using ABI::Windows::Media::ISystemMediaTransportControlsDisplayUpdater;
using ABI::Windows::Media::MediaPlaybackStatus_Paused;
using ABI::Windows::Media::MediaPlaybackStatus_Playing;
using ABI::Windows::Media::MediaPlaybackType_Music;
using ABI::Windows::Media::SystemMediaTransportControls;
using ABI::Windows::Media::SystemMediaTransportControlsButton;
using ABI::Windows::Media::SystemMediaTransportControlsButtonPressedEventArgs;
using ABI::Windows::Media::SystemMediaTransportControlsButton_Next;
using ABI::Windows::Media::SystemMediaTransportControlsButton_Pause;
using ABI::Windows::Media::SystemMediaTransportControlsButton_Play;
using ABI::Windows::Media::SystemMediaTransportControlsButton_Previous;
using ABI::Windows::Media::SystemMediaTransportControlsButton_Stop;
using Microsoft::WRL::Callback;
using Microsoft::WRL::ComPtr;
using Microsoft::WRL::Wrappers::HString;
using Microsoft::WRL::Wrappers::HStringReference;

std::wstring Utf8ToWide(const std::string& utf8) {
  if (utf8.empty()) return std::wstring();
  int len = MultiByteToWideChar(CP_UTF8, 0, utf8.data(),
                                static_cast<int>(utf8.size()), nullptr, 0);
  if (len <= 0) return std::wstring();
  std::wstring out(static_cast<size_t>(len), L'\0');
  MultiByteToWideChar(CP_UTF8, 0, utf8.data(), static_cast<int>(utf8.size()),
                      out.data(), len);
  return out;
}

std::string ReadStringArg(const flutter::EncodableMap& args, const char* key) {
  auto it = args.find(flutter::EncodableValue(key));
  if (it == args.end()) return std::string();
  if (const auto* s = std::get_if<std::string>(&it->second)) {
    return *s;
  }
  return std::string();
}

bool ReadBoolArg(const flutter::EncodableMap& args, const char* key,
                 bool fallback) {
  auto it = args.find(flutter::EncodableValue(key));
  if (it == args.end()) return fallback;
  if (const auto* b = std::get_if<bool>(&it->second)) {
    return *b;
  }
  return fallback;
}

}  // namespace

SmtcController::~SmtcController() { Shutdown(); }

bool SmtcController::Initialize(HWND hwnd, flutter::BinaryMessenger* messenger) {
  if (hwnd == nullptr || messenger == nullptr) return false;
  hwnd_ = hwnd;
  shutting_down_.store(false);

  const HRESULT ro_hr = ::RoInitialize(RO_INIT_SINGLETHREADED);
  if (FAILED(ro_hr) && ro_hr != RPC_E_CHANGED_MODE) {
    return false;
  }

  ComPtr<ISystemMediaTransportControlsInterop> interop;
  HRESULT hr = RoGetActivationFactory(
      HStringReference(
          RuntimeClass_Windows_Media_SystemMediaTransportControls)
          .Get(),
      IID_PPV_ARGS(&interop));
  if (FAILED(hr) || !interop) {
    return false;
  }

  hr = interop->GetForWindow(hwnd_, IID_PPV_ARGS(&smtc_));
  if (FAILED(hr) || !smtc_) {
    return false;
  }

  auto handler = Callback<ITypedEventHandler<
      SystemMediaTransportControls*,
      SystemMediaTransportControlsButtonPressedEventArgs*>>(
      [this, hwnd_target = hwnd_](
          ISystemMediaTransportControls*,
          ISystemMediaTransportControlsButtonPressedEventArgs* args) -> HRESULT {
        if (shutting_down_.load() || !args || !hwnd_target) return S_OK;
        SystemMediaTransportControlsButton button{};
        if (SUCCEEDED(args->get_Button(&button))) {
          PostMessageW(hwnd_target, kSmtcActionMessage,
                       static_cast<WPARAM>(button), 0);
        }
        return S_OK;
      });

  if (handler && SUCCEEDED(smtc_->add_ButtonPressed(handler.Get(), &button_token_))) {
    has_button_token_ = true;
  }

  channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      messenger, "omnibili/smtc",
      &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        if (shutting_down_.load()) {
          result->Success();
          return;
        }
        HandleMethodCall(call, std::move(result));
      });

  return true;
}

void SmtcController::HandleMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const auto* args = std::get_if<flutter::EncodableMap>(call.arguments());
  if (call.method_name() == "updateMetadata") {
    if (args) {
      UpdateMetadata(*args);
    }
    result->Success();
    return;
  }
  if (call.method_name() == "updatePlaybackStatus") {
    bool is_playing = args ? ReadBoolArg(*args, "isPlaying", false) : false;
    UpdatePlaybackStatus(is_playing);
    result->Success();
    return;
  }
  if (call.method_name() == "clear") {
    ClearMetadata();
    result->Success();
    return;
  }
  result->NotImplemented();
}

void SmtcController::UpdateMetadata(const flutter::EncodableMap& args) {
  if (shutting_down_.load() || !smtc_) return;
  const std::wstring title = Utf8ToWide(ReadStringArg(args, "title"));
  const std::wstring artist = Utf8ToWide(ReadStringArg(args, "artist"));
  const bool can_next = ReadBoolArg(args, "canNext", false);
  const bool can_prev = ReadBoolArg(args, "canPrev", false);

  smtc_->put_IsEnabled(TRUE);
  smtc_->put_IsPlayEnabled(TRUE);
  smtc_->put_IsPauseEnabled(TRUE);
  smtc_->put_IsStopEnabled(TRUE);
  smtc_->put_IsNextEnabled(can_next ? TRUE : FALSE);
  smtc_->put_IsPreviousEnabled(can_prev ? TRUE : FALSE);

  ComPtr<ISystemMediaTransportControlsDisplayUpdater> updater;
  if (FAILED(smtc_->get_DisplayUpdater(&updater)) || !updater) return;

  updater->put_Type(MediaPlaybackType_Music);

  ComPtr<IMusicDisplayProperties> music;
  if (SUCCEEDED(updater->get_MusicProperties(&music)) && music) {
    HString h_title;
    h_title.Set(title.c_str(), static_cast<unsigned int>(title.size()));
    music->put_Title(h_title.Get());

    HString h_artist;
    h_artist.Set(artist.c_str(), static_cast<unsigned int>(artist.size()));
    music->put_Artist(h_artist.Get());
  }

  updater->Update();
}

void SmtcController::UpdatePlaybackStatus(bool is_playing) {
  if (shutting_down_.load() || !smtc_) return;
  smtc_->put_PlaybackStatus(is_playing ? MediaPlaybackStatus_Playing
                                       : MediaPlaybackStatus_Paused);
}

void SmtcController::ClearMetadata() {
  if (shutting_down_.load() || !smtc_) return;
  ComPtr<ISystemMediaTransportControlsDisplayUpdater> updater;
  if (SUCCEEDED(smtc_->get_DisplayUpdater(&updater)) && updater) {
    updater->ClearAll();
  }
  smtc_->put_IsEnabled(FALSE);
}

void SmtcController::HandleWindowMessage(WPARAM wparam) {
  if (shutting_down_.load() || !channel_) return;
  const auto button = static_cast<SystemMediaTransportControlsButton>(wparam);
  std::string action;
  switch (button) {
    case SystemMediaTransportControlsButton_Play:
      action = "play";
      break;
    case SystemMediaTransportControlsButton_Pause:
      action = "pause";
      break;
    case SystemMediaTransportControlsButton_Next:
      action = "next";
      break;
    case SystemMediaTransportControlsButton_Previous:
      action = "previous";
      break;
    case SystemMediaTransportControlsButton_Stop:
      action = "stop";
      break;
    default:
      return;
  }
  channel_->InvokeMethod(
      "onAction", std::make_unique<flutter::EncodableValue>(action));
}

void SmtcController::Shutdown() {
  shutting_down_.store(true);
  if (smtc_ && has_button_token_) {
    smtc_->remove_ButtonPressed(button_token_);
    has_button_token_ = false;
  }
  if (smtc_) {
    smtc_->put_IsEnabled(FALSE);
  }
  smtc_.Reset();
  channel_.reset();
  hwnd_ = nullptr;
}
