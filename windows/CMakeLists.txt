# Project-level configuration.
cmake_minimum_required(VERSION 3.14)
project(notium LANGUAGES CXX)

# The name of the executable created for the application. Change this to change
# the on-disk name of your application.
set(BINARY_NAME "notium")

# Notium dev (--dart-define=NOTIUM_CHANNEL=dev) : nom et dossier de données à
# part, comme sous Linux et Android (bug du 29/12/2026 : il ouvrait les vraies
# notes). Flutter écrit les --dart-define dans generated_config.cmake, chacun
# encodé en base64 : « Tk9USVVNX0NIQU5ORUw9ZGV2 » est « NOTIUM_CHANNEL=dev ».
set(NOTIUM_DEV OFF)
set(NOTIUM_GENERATED_CONFIG
  "${CMAKE_CURRENT_SOURCE_DIR}/flutter/ephemeral/generated_config.cmake")
if(EXISTS "${NOTIUM_GENERATED_CONFIG}")
  file(READ "${NOTIUM_GENERATED_CONFIG}" NOTIUM_CONFIG_TEXT)
  string(FIND "${NOTIUM_CONFIG_TEXT}" "Tk9USVVNX0NIQU5ORUw9ZGV2" NOTIUM_DEV_AT)
  if(NOT NOTIUM_DEV_AT EQUAL -1)
    set(NOTIUM_DEV ON)
  endif()
endif()

# Explicitly opt in to modern CMake behaviors to avoid warnings with recent
# versions of CMake.
cmake_policy(VERSION 3.14...3.25)

# Define build configuration option.
get_property(IS_MULTICONFIG GLOBAL PROPERTY GENERATOR_IS_MULTI_CONFIG)
if(IS_MULTICONFIG)
  set(CMAKE_CONFIGURATION_TYPES "Debug;Profile;Release"
    CACHE STRING "" FORCE)
else()
  if(NOT CMAKE_BUILD_TYPE AND NOT CMAKE_CONFIGURATION_TYPES)
    set(CMAKE_BUILD_TYPE "Debug" CACHE
      STRING "Flutter build mode" FORCE)
    set_property(CACHE CMAKE_BUILD_TYPE PROPERTY STRINGS
      "Debug" "Profile" "Release")
  endif()
endif()
# Define settings for the Profile build mode.
set(CMAKE_EXE_LINKER_FLAGS_PROFILE "${CMAKE_EXE_LINKER_FLAGS_RELEASE}")
set(CMAKE_SHARED_LINKER_FLAGS_PROFILE "${CMAKE_SHARED_LINKER_FLAGS_RELEASE}")
set(CMAKE_C_FLAGS_PROFILE "${CMAKE_C_FLAGS_RELEASE}")
set(CMAKE_CXX_FLAGS_PROFILE "${CMAKE_CXX_FLAGS_RELEASE}")

# Use Unicode for all projects.
add_definitions(-DUNICODE -D_UNICODE)

# Compilation settings that should be applied to most targets.
#
# Be cautious about adding new options here, as plugins use this function by
# default. In most cases, you should add new options to specific targets instead
# of modifying this function.
function(APPLY_STANDARD_SETTINGS TARGET)
  target_compile_features(${TARGET} PUBLIC cxx_std_17)
  target_compile_options(${TARGET} PRIVATE /W4 /WX /wd4100)
  target_compile_options(${TARGET} PRIVATE /EHsc)
  target_compile_definitions(${TARGET} PRIVATE "_HAS_EXCEPTIONS=0")
  target_compile_definitions(${TARGET} PRIVATE "$<$<CONFIG:Debug>:_DEBUG>")
endfunction()

# Flutter library and tool build rules.
set(FLUTTER_MANAGED_DIR "${CMAKE_CURRENT_SOURCE_DIR}/flutter")
add_subdirectory(${FLUTTER_MANAGED_DIR})

# Application build; see runner/CMakeLists.txt.
add_subdirectory("runner")


# Generated plugin build rules, which manage building the plugins and adding
# them to the application.
include(flutter/generated_plugins.cmake)

# Media Foundation, dont l'enregistrement vocal a besoin, est absent des
# éditions « N » de Windows et ne peut pas être livré avec l'application. Ces
# bibliothèques ne sont donc chargées qu'au premier enregistrement : sans elles,
# Notium se lance et masque le bouton du micro (bug du 24/12/2026, voir
# windowsMediaLibraries dans lib/app/voice_device.dart).
target_link_libraries(record_windows_plugin PRIVATE delayimp.lib)
target_link_options(record_windows_plugin PRIVATE
  /DELAYLOAD:mf.dll /DELAYLOAD:mfplat.dll /DELAYLOAD:mfreadwrite.dll)

# libopus, pour les notes vocales (enregistrement et lecture) : compilée depuis
# le fork notium/opus, figée sur le commit de la version 1.5.2 (avril 2024).
# Seule opus.dll est livrée, à côté de notium.exe : les règles d'installation
# propres à libopus (en-têtes, .lib) sont écartées par EXCLUDE_FROM_ALL.
include(FetchContent)
FetchContent_Declare(opus
  GIT_REPOSITORY https://github.com/notium/opus.git
  GIT_TAG ddbe48383984d56acd9e1ab6a090c54ca6b735a6
  # Téléchargement seul : le sous-dossier est ajouté ci-dessous.
  SOURCE_SUBDIR notium-pas-de-cmake
)
FetchContent_MakeAvailable(opus)
set(OPUS_BUILD_SHARED_LIBRARY ON CACHE BOOL "" FORCE)
set(OPUS_BUILD_TESTING OFF CACHE BOOL "" FORCE)
set(OPUS_BUILD_PROGRAMS OFF CACHE BOOL "" FORCE)
set(OPUS_INSTALL_PKG_CONFIG_MODULE OFF CACHE BOOL "" FORCE)
set(OPUS_INSTALL_CMAKE_CONFIG_MODULE OFF CACHE BOOL "" FORCE)
add_subdirectory("${opus_SOURCE_DIR}" "${opus_BINARY_DIR}" EXCLUDE_FROM_ALL)
add_dependencies(${BINARY_NAME} opus)


# === Installation ===
# Support files are copied into place next to the executable, so that it can
# run in place. This is done instead of making a separate bundle (as on Linux)
# so that building and running from within Visual Studio will work.
set(BUILD_BUNDLE_DIR "$<TARGET_FILE_DIR:${BINARY_NAME}>")
# Make the "install" step default, as it's required to run.
set(CMAKE_VS_INCLUDE_INSTALL_TO_DEFAULT_BUILD 1)
if(CMAKE_INSTALL_PREFIX_INITIALIZED_TO_DEFAULT)
  set(CMAKE_INSTALL_PREFIX "${BUILD_BUNDLE_DIR}" CACHE PATH "..." FORCE)
endif()

set(INSTALL_BUNDLE_DATA_DIR "${CMAKE_INSTALL_PREFIX}/data")
set(INSTALL_BUNDLE_LIB_DIR "${CMAKE_INSTALL_PREFIX}")

install(TARGETS ${BINARY_NAME} RUNTIME DESTINATION "${CMAKE_INSTALL_PREFIX}"
  COMPONENT Runtime)

install(FILES "${FLUTTER_ICU_DATA_FILE}" DESTINATION "${INSTALL_BUNDLE_DATA_DIR}"
  COMPONENT Runtime)

install(FILES "${FLUTTER_LIBRARY}" DESTINATION "${INSTALL_BUNDLE_LIB_DIR}"
  COMPONENT Runtime)

install(FILES "$<TARGET_FILE:opus>" DESTINATION "${INSTALL_BUNDLE_LIB_DIR}"
  COMPONENT Runtime)

# Bibliothèques d'exécution Visual C++, livrées à côté de notium.exe : un PC où
# elles ne sont pas installées ne peut pas lancer Notium sans elles (bug du
# 24/12/2026). Liste donnée par la documentation de Flutter ; elles viennent de
# Visual Studio, qui en autorise la redistribution.
set(CMAKE_INSTALL_SYSTEM_RUNTIME_LIBS_SKIP TRUE)
include(InstallRequiredSystemLibraries)
foreach(VC_RUNTIME_DLL msvcp140.dll vcruntime140.dll vcruntime140_1.dll)
  set(VC_RUNTIME_PATH "")
  foreach(CANDIDATE ${CMAKE_INSTALL_SYSTEM_RUNTIME_LIBS})
    get_filename_component(CANDIDATE_NAME "${CANDIDATE}" NAME)
    string(TOLOWER "${CANDIDATE_NAME}" CANDIDATE_NAME)
    if(CANDIDATE_NAME STREQUAL VC_RUNTIME_DLL)
      set(VC_RUNTIME_PATH "${CANDIDATE}")
    endif()
  endforeach()
  if(NOT VC_RUNTIME_PATH)
    message(FATAL_ERROR "${VC_RUNTIME_DLL} introuvable dans Visual Studio")
  endif()
  install(FILES "${VC_RUNTIME_PATH}" DESTINATION "${INSTALL_BUNDLE_LIB_DIR}"
    COMPONENT Runtime)
endforeach()

if(PLUGIN_BUNDLED_LIBRARIES)
  install(FILES "${PLUGIN_BUNDLED_LIBRARIES}"
    DESTINATION "${INSTALL_BUNDLE_LIB_DIR}"
    COMPONENT Runtime)
endif()

# Copy the native assets provided by the hook/build.dart from all packages.
set(NATIVE_ASSETS_DIR "${PROJECT_BUILD_DIR}native_assets/windows/")
install(DIRECTORY "${NATIVE_ASSETS_DIR}"
   DESTINATION "${INSTALL_BUNDLE_LIB_DIR}"
   COMPONENT Runtime)

# Fully re-copy the assets directory on each build to avoid having stale files
# from a previous install.
set(FLUTTER_ASSET_DIR_NAME "flutter_assets")
install(CODE "
  file(REMOVE_RECURSE \"${INSTALL_BUNDLE_DATA_DIR}/${FLUTTER_ASSET_DIR_NAME}\")
  " COMPONENT Runtime)
install(DIRECTORY "${PROJECT_BUILD_DIR}/${FLUTTER_ASSET_DIR_NAME}"
  DESTINATION "${INSTALL_BUNDLE_DATA_DIR}" COMPONENT Runtime)

# Install the AOT library on non-Debug builds only.
install(FILES "${AOT_LIBRARY}" DESTINATION "${INSTALL_BUNDLE_DATA_DIR}"
  CONFIGURATIONS Profile;Release
  COMPONENT Runtime)
