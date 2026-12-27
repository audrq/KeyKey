cmake_minimum_required(VERSION 3.14)
project(runner LANGUAGES C CXX)

# Define the application target. To change its name, change BINARY_NAME in the
# top-level CMakeLists.txt, not the value here, or `flutter run` will no longer
# work.
#
# Any new source files that you add to the application should be added here.
add_executable(${BINARY_NAME} WIN32
  "flutter_window.cpp"
  "app_packages_api.cpp"
  "biometric_api.cpp"
  "browser_pipe.cpp"
  "browser_pipe_name.cpp"
  "clipboard_api.cpp"
  "desktop_api.cpp"
  "focus_restorer.cpp"
  "single_instance.cpp"
  "surface_recovery.h"
  "tray_icon.cpp"
  "platform_api.g.cpp"
  "web_link_api.cpp"
  "window_geometry.cpp"
  "window_protection.cpp"
  "main.cpp"
  "utils.cpp"
  "win32_window.cpp"
  "${FLUTTER_MANAGED_DIR}/generated_plugin_registrant.cc"
  "Runner.rc"
  "runner.exe.manifest"
)

# Apply the standard set of build settings. This can be removed for applications
# that need different build settings.
apply_standard_settings(${BINARY_NAME})

# Add preprocessor definitions for the build version.
target_compile_definitions(${BINARY_NAME} PRIVATE "FLUTTER_VERSION=\"${FLUTTER_VERSION}\"")
target_compile_definitions(${BINARY_NAME} PRIVATE "FLUTTER_VERSION_MAJOR=${FLUTTER_VERSION_MAJOR}")
target_compile_definitions(${BINARY_NAME} PRIVATE "FLUTTER_VERSION_MINOR=${FLUTTER_VERSION_MINOR}")
target_compile_definitions(${BINARY_NAME} PRIVATE "FLUTTER_VERSION_PATCH=${FLUTTER_VERSION_PATCH}")
target_compile_definitions(${BINARY_NAME} PRIVATE "FLUTTER_VERSION_BUILD=${FLUTTER_VERSION_BUILD}")

# Disable Windows macros that collide with C++ standard library functions.
target_compile_definitions(${BINARY_NAME} PRIVATE "NOMINMAX")

# Yerel hata iletisindeki Türkçe harfler sistem kod sayfasına bağlı kalmasın.
set_source_files_properties(flutter_window.cpp PROPERTIES
  COMPILE_OPTIONS "/utf-8")

# Add dependency libraries and include directories. Add any application-specific
# dependencies here.
target_link_libraries(${BINARY_NAME} PRIVATE flutter flutter_wrapper_app)
target_link_libraries(${BINARY_NAME} PRIVATE "dwmapi.lib")
# İçe aktarma kriptosu (C) ve Argon2 başvuru kodu: exe'den dışa açılır, Dart
# FFI ile çağırır. Argon2 depodaki kaynaktan derlenir (Android'le aynı);
# üçüncü taraf kodu çalıştırıcının /W4 /WX kuralına girmez.
set(ARGON2 "${CMAKE_CURRENT_SOURCE_DIR}/../../android/third_party/argon2")
add_library(keykey_import_crypto OBJECT
  "import_crypto.c"
  "${ARGON2}/src/argon2.c"
  "${ARGON2}/src/core.c"
  "${ARGON2}/src/ref.c"
  "${ARGON2}/src/thread.c"
  "${ARGON2}/src/encoding.c"
  "${ARGON2}/src/blake2/blake2b.c"
)
target_include_directories(keykey_import_crypto PRIVATE
  "${ARGON2}/include" "${ARGON2}/src")
# Argon2'nin kodlama dosyasındaki sprintf; KeyKey kodlamayı kullanmaz.
target_compile_definitions(keykey_import_crypto PRIVATE _CRT_SECURE_NO_WARNINGS)
target_sources(${BINARY_NAME} PRIVATE $<TARGET_OBJECTS:keykey_import_crypto>)
target_link_libraries(${BINARY_NAME} PRIVATE "bcrypt.lib" "crypt32.lib")
target_link_libraries(${BINARY_NAME} PRIVATE "gdiplus.lib" "version.lib" "wtsapi32.lib")
# Windows Hello (C++/WinRT). C++/WinRT, C++17'de kaldırılan eski
# coroutine başlıklarını kullanır; çalıştırıcı C++20 ile derlenir.
target_compile_features(${BINARY_NAME} PRIVATE cxx_std_20)
target_link_libraries(${BINARY_NAME} PRIVATE "windowsapp.lib")
target_include_directories(${BINARY_NAME} PRIVATE "${CMAKE_SOURCE_DIR}")

# Run the Flutter tool portions of the build. This must not be removed.
add_dependencies(${BINARY_NAME} flutter_assemble)
