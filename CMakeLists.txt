cmake_minimum_required(VERSION 3.21)
project(Pulsar VERSION 0.1.0 LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)
find_package(Qt6 6.8 REQUIRED COMPONENTS Quick QuickControls2 Network HttpServer Svg)
find_package(SQLite3 REQUIRED)
qt_add_executable(pulsar MACOSX_BUNDLE
    src/plugins/PluginManager.cpp src/Docker.cpp src/main.cpp src/VideoPaper.cpp src/Board.cpp src/Control.cpp src/Config.cpp src/Metrics.cpp src/Web.cpp src/Timeline.cpp
    src/backend/TerminalBackend.cpp src/backend/TerminalLineModel.cpp)
target_include_directories(pulsar SYSTEM PRIVATE third_party)
target_link_libraries(pulsar PRIVATE Qt6::Quick Qt6::QuickControls2 Qt6::Network
    Qt6::HttpServer Qt6::Svg)
if(TARGET SQLite3::SQLite3)
    target_link_libraries(pulsar PRIVATE SQLite3::SQLite3)
else()
    target_link_libraries(pulsar PRIVATE SQLite::SQLite3)
endif()
if(CMAKE_SYSTEM_NAME STREQUAL "Linux")
    find_package(PkgConfig REQUIRED)
    pkg_check_modules(DRM REQUIRED IMPORTED_TARGET libdrm)
    target_link_libraries(pulsar PRIVATE PkgConfig::DRM)
    target_sources(pulsar PRIVATE src/SystemMonitor.cpp src/backend/DisplayBackend.cpp
        src/backend/SystemStatsBackend.cpp src/backend/SystemDetailsBackend.cpp
        src/backend/LedBackend.cpp src/backend/WifiBackend.cpp
        src/plugins/OrbitalApi.cpp)
    find_library(UTIL_LIB util)
    if(UTIL_LIB)
        target_link_libraries(pulsar PRIVATE ${UTIL_LIB})
    endif()
endif()
qt_add_resources(pulsar ui PREFIX "/MyDesktop/Backend" FILES
    plugins/chart/manifest.json plugins/chart/Card.qml plugins/docker/manifest.json plugins/docker/Card.qml plugins/docker/Detail.qml
    web/src/chart.mjs web/src/grid.mjs web/src/health.mjs qml/Timeline.qml web/src/adaptive.mjs qml/NetworkCard.qml qml/CircleProgress.qml qml/LineChart.qml qml/Widget.qml assets/settings.svg assets/terminal.svg qml/Panel.qml qml/ServicePage.qml qml/CardPeek.qml qml/Trend.qml qml/TerminalPage.qml qml/TerminalView.qml
    qml/InputSettings.qml qml/TerminalColorSchemePage.qml qml/CustomKeyboard.qml
    assets/back.svg assets/backspace.svg assets/shift.svg assets/shift-filled.svg)
qt_add_resources(pulsar orbital PREFIX "/MyDesktop/Backend" FILES
    qml/Main.qml qml/MacMonitor.qml qml/SettingsPage.qml qml/SystemDetailsPage.qml
    qml/AboutPage.qml qml/LedPage.qml qml/WifiPage.qml qml/WifiConnectPage.qml qml/PluginsPage.qml
    assets/logo.svg assets/power.svg assets/restart.svg assets/refresh.svg assets/lock.svg
    assets/check.svg assets/wifi.svg assets/brightness.svg assets/light.svg assets/wifi-off.svg
    assets/wifi_4.svg assets/wifi_3.svg assets/wifi_2.svg assets/wifi_1.svg assets/wifi_0.svg
    assets/eye.svg assets/eye-off.svg assets/info.svg assets/list.svg assets/linux.svg
    assets/delete.svg assets/screen-off.svg assets/plug.svg)
option(ORBITAL_BUILD_PLUGINS "Bundle Orbital audio, Bluetooth and modem plugins" OFF)
if(ORBITAL_BUILD_PLUGINS)
    file(GLOB_RECURSE bundled CONFIGURE_DEPENDS RELATIVE "${CMAKE_CURRENT_SOURCE_DIR}"
        plugins/sound/* plugins/bluetooth/* plugins/modem/*)
    qt_add_resources(pulsar plugins PREFIX "/MyDesktop/Backend" FILES ${bundled})
endif()
qt_add_resources(pulsar data PREFIX "/" FILES config/default.toml shaders/ambient.frag.qsb)
set(WEB_ROOT "${CMAKE_CURRENT_SOURCE_DIR}/web")
set(STUDIO ${WEB_ROOT}/dist/index.html ${WEB_ROOT}/dist/studio.js ${WEB_ROOT}/dist/studio.css)
option(PULSAR_PREBUILT_WEB "Use a previously built web/dist" OFF)
if(NOT PULSAR_PREBUILT_WEB)
    find_program(NPM npm REQUIRED)
    file(GLOB_RECURSE web_sources CONFIGURE_DEPENDS "${WEB_ROOT}/src/*")
    add_custom_command(OUTPUT ${WEB_ROOT}/node_modules/.installed
        COMMAND ${NPM} ci --no-audit --no-fund
        COMMAND ${CMAKE_COMMAND} -E touch node_modules/.installed
        DEPENDS web/package.json web/package-lock.json WORKING_DIRECTORY ${WEB_ROOT})
    add_custom_command(OUTPUT ${STUDIO}
        COMMAND ${NPM} run build WORKING_DIRECTORY ${WEB_ROOT}
        DEPENDS ${WEB_ROOT}/node_modules/.installed ${web_sources} shaders/ambient.frag web/index.html web/vite.config.js)
    add_custom_target(studio_assets DEPENDS ${STUDIO})
    add_dependencies(pulsar studio_assets)
endif()
qt_add_resources(pulsar studio PREFIX "/web" BASE "${WEB_ROOT}/dist" FILES ${STUDIO})
set_target_properties(pulsar PROPERTIES MACOSX_BUNDLE_BUNDLE_NAME Pulsar
    MACOSX_BUNDLE_GUI_IDENTIFIER io.pulsar.dashboard)
if(APPLE)
    set_source_files_properties(packaging/Pulsar.icns PROPERTIES MACOSX_PACKAGE_LOCATION Resources)
    target_sources(pulsar PRIVATE packaging/Pulsar.icns)
    set_target_properties(pulsar PROPERTIES MACOSX_BUNDLE_ICON_FILE Pulsar.icns)
    target_link_libraries(pulsar PRIVATE "-framework IOKit" "-framework CoreFoundation")
    set_target_properties(pulsar PROPERTIES OUTPUT_NAME Pulsar)
endif()
include(GNUInstallDirs)
install(TARGETS pulsar BUNDLE DESTINATION . RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
if(UNIX AND NOT APPLE)
    install(FILES packaging/pulsar.desktop DESTINATION share/applications)
    install(FILES packaging/pulsar.svg DESTINATION share/icons/hicolor/scalable/apps)
    install(FILES packaging/pulsar.service packaging/pulsar-collector.service config/default.toml DESTINATION share/pulsar)
endif()
enable_testing()
add_test(NAME config COMMAND pulsar --check ${CMAKE_CURRENT_SOURCE_DIR}/config/default.toml)
# Qt 6.8 injects the retired Carbon OpenGL framework even on new SDKs.
if(APPLE AND TARGET WrapOpenGL::WrapOpenGL)
    get_target_property(frameworks WrapOpenGL::WrapOpenGL INTERFACE_LINK_LIBRARIES)
    list(FILTER frameworks EXCLUDE REGEX "AGL")
    set_property(TARGET WrapOpenGL::WrapOpenGL PROPERTY INTERFACE_LINK_LIBRARIES "${frameworks}")
endif()

option(PULSAR_TEST_UI "Build the automated UI test runner in place of the app" OFF)
if(PULSAR_TEST_UI)
    find_package(Qt6 REQUIRED COMPONENTS Test)
    target_link_libraries(pulsar PRIVATE Qt6::Test)
    target_compile_definitions(pulsar PRIVATE PULSAR_TEST_UI)
    add_executable(device-health-tests tests/DeviceHealth.cpp)
    target_link_libraries(device-health-tests PRIVATE Qt6::Core)
    target_compile_options(device-health-tests PRIVATE -UNDEBUG)
    add_test(NAME health COMMAND device-health-tests)
    add_test(NAME interaction COMMAND pulsar)
    set_tests_properties(interaction PROPERTIES ENVIRONMENT "QT_QPA_PLATFORM=offscreen;QT_QUICK_BACKEND=software")
endif()
