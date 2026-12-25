cmake_minimum_required(VERSION 3.15)
project(lilygo_aec3 LANGUAGES C CXX)

string(REPLACE "/MDd" "/MD" CMAKE_CXX_FLAGS_DEBUG "${CMAKE_CXX_FLAGS_DEBUG}")
string(REPLACE "/MDd" "/MD" CMAKE_C_FLAGS_DEBUG "${CMAKE_C_FLAGS_DEBUG}")

set(WAP_ROOT "${CMAKE_CURRENT_SOURCE_DIR}/../../third_party/webrtc-audio-processing")
set(WAP_BUILD "${WAP_ROOT}/build")
set(WAP_ABSL_ROOT "${WAP_ROOT}/subprojects/abseil-cpp-20240722.0")

add_library(lilygo_aec3 SHARED
  "lilygo_aec3.cpp"
)

# Match prebuilt Release /MD static archives (webrtc-audio-processing v2.1).
# Safe for both Debug and Release Flutter builds because lilygo_aec3 exposes a pure C ABI.
set_property(TARGET lilygo_aec3 PROPERTY MSVC_RUNTIME_LIBRARY "MultiThreadedDLL")

target_compile_features(lilygo_aec3 PRIVATE cxx_std_20)
target_compile_definitions(lilygo_aec3 PRIVATE
  NOMINMAX
  WIN32_LEAN_AND_MEAN
  WEBRTC_WIN
  WEBRTC_APM_DEBUG_DUMP=0
  _CRT_SECURE_NO_WARNINGS
  _ITERATOR_DEBUG_LEVEL=0
)
target_compile_options(lilygo_aec3 PRIVATE /W0 /EHsc /utf-8)
target_include_directories(lilygo_aec3 PRIVATE
  "${CMAKE_CURRENT_SOURCE_DIR}"
  "${WAP_ROOT}/webrtc"
  "${WAP_ABSL_ROOT}"
)

file(GLOB WAP_ABSL_LIBS "${WAP_BUILD}/subprojects/abseil-cpp-20240722.0/libabsl_*.a")

target_link_libraries(lilygo_aec3 PRIVATE
  "${WAP_BUILD}/webrtc/modules/audio_processing/libwebrtc-audio-processing-2.a"
  "${WAP_BUILD}/webrtc/modules/audio_processing/libwebrtc_audio_processing_privatearch.a"
  "${WAP_BUILD}/webrtc/common_audio/libcommon_audio.a"
  "${WAP_BUILD}/webrtc/common_audio/libcommon_audio_avx.a"
  "${WAP_BUILD}/webrtc/common_audio/libcommon_audio_sse2.a"
  "${WAP_BUILD}/webrtc/modules/third_party/fft/liblibfft.a"
  "${WAP_BUILD}/webrtc/third_party/pffft/liblibpffft.a"
  "${WAP_BUILD}/webrtc/third_party/rnnoise/liblibrnnoise.a"
  "${WAP_BUILD}/webrtc/api/liblibapi.a"
  "${WAP_BUILD}/webrtc/rtc_base/liblibbase.a"
  "${WAP_BUILD}/webrtc/system_wrappers/libsystem_wrappers.a"
  ${WAP_ABSL_LIBS}
  ole32
  winmm
  avrt
)
