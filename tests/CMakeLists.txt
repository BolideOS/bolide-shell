cmake_minimum_required(VERSION 3.16)

if(CMAKE_SOURCE_DIR STREQUAL CMAKE_CURRENT_SOURCE_DIR)
    project(bolide-shell-tests LANGUAGES CXX)
endif()

set(CMAKE_AUTOMOC ON)
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(Qt5 COMPONENTS Core DBus Quick Test REQUIRED)

add_executable(tst_powerddisplayadapter
    tst_powerddisplayadapter.cpp
    ../src/powerddisplayadapter.cpp
    ../src/powerddisplayadapter.h
    ../src/powerddisplaytransport.cpp
    ../src/powerddisplaytransport.h
    ../src/powerdqnameddisplaytransport.cpp
    ../src/powerdqnameddisplaytransport.h)

target_include_directories(tst_powerddisplayadapter PRIVATE
    ${CMAKE_CURRENT_SOURCE_DIR}/../src)
target_link_libraries(tst_powerddisplayadapter PRIVATE
    Qt5::Core Qt5::DBus Qt5::Test)
target_compile_definitions(tst_powerddisplayadapter PRIVATE
    BOLIDE_POWERD_XML_PATH=\"${CMAKE_CURRENT_SOURCE_DIR}/../../bolide-powerd/src/org.bolideos.powerd.xml\")

enable_testing()
add_test(NAME tst_powerddisplayadapter
    COMMAND tst_powerddisplayadapter)

add_executable(tst_fitnessshellhost
    tst_fitnessshellhost.cpp
    ../src/fitnessruntimebackend.cpp
    ../src/fitnessruntimebackend.h
    ../src/fitnessshellhost.cpp
    ../src/fitnessshellhost.h)
target_include_directories(tst_fitnessshellhost PRIVATE
    ${CMAKE_CURRENT_SOURCE_DIR}/../src)
target_link_libraries(tst_fitnessshellhost PRIVATE
    Qt5::Core Qt5::Quick Qt5::Test)
add_test(NAME tst_fitnessshellhost
    COMMAND tst_fitnessshellhost)

add_executable(tst_fontcatalog
    tst_fontcatalog.cpp
    ../src/fontcatalog.cpp
    ../src/fontcatalog.h)
target_include_directories(tst_fontcatalog PRIVATE
    ${CMAKE_CURRENT_SOURCE_DIR}/../src)
target_link_libraries(tst_fontcatalog PRIVATE
    Qt5::Gui Qt5::Test)
add_test(NAME tst_fontcatalog
    COMMAND tst_fontcatalog)
set_tests_properties(tst_fontcatalog PROPERTIES
    ENVIRONMENT "QT_QPA_PLATFORM=offscreen")

add_executable(tst_glanceregistry
    tst_glanceregistry.cpp
    ../src/glanceregistry.cpp
    ../src/glanceregistry.h)
target_include_directories(tst_glanceregistry PRIVATE
    ${CMAKE_CURRENT_SOURCE_DIR}/../src)
target_link_libraries(tst_glanceregistry PRIVATE
    Qt5::Core Qt5::DBus Qt5::Test)
find_program(DBUS_RUN_SESSION dbus-run-session)
if(DBUS_RUN_SESSION)
    add_test(NAME tst_glanceregistry
        COMMAND ${DBUS_RUN_SESSION} -- $<TARGET_FILE:tst_glanceregistry>)
else()
    add_test(NAME tst_glanceregistry
        COMMAND tst_glanceregistry)
endif()

add_executable(tst_adaptiveui
    tst_adaptiveui.cpp
    ../src/fontcatalog.cpp
    ../src/fontcatalog.h
    ../src/gesturefilterarea.cpp
    ../src/gesturefilterarea.h
    ../src/resources.qrc)
set_target_properties(tst_adaptiveui PROPERTIES AUTORCC ON)
target_include_directories(tst_adaptiveui PRIVATE
    ${CMAKE_CURRENT_SOURCE_DIR}/../src)
target_link_libraries(tst_adaptiveui PRIVATE
    Qt5::Qml Qt5::Quick Qt5::Gui Qt5::Test)
target_compile_definitions(tst_adaptiveui PRIVATE
    ADAPTIVE_QML_TEST="${CMAKE_CURRENT_SOURCE_DIR}/tst_adaptive_ui.qml"
    STRIDE_WATCHFACE_QML="${CMAKE_CURRENT_SOURCE_DIR}/../src/watchfaces/020-stride.qml"
    SHELL_WALLPAPERS_DIR="${CMAKE_CURRENT_SOURCE_DIR}/../wallpapers"
    MOCK_FITNESS_VIEW="${CMAKE_CURRENT_SOURCE_DIR}/mock_fitness_view.qml"
    SETTINGS_MAIN_QML="${CMAKE_CURRENT_SOURCE_DIR}/../src/qml/settings/main.qml"
    STANDALONE_WALLPAPER_QML_DIR="${CMAKE_CURRENT_SOURCE_DIR}/../../bolide-settings/src/qml"
    PROFILE_EDIT_QML="${CMAKE_CURRENT_SOURCE_DIR}/../src/qml/settings/ProfileEditPage.qml"
    AUTOMATION_EDIT_QML="${CMAKE_CURRENT_SOURCE_DIR}/../src/qml/settings/AutomationEditPage.qml"
    SHELL_MOCK_QML_DIR="${CMAKE_CURRENT_SOURCE_DIR}/../../bolide-settings/tests/mock-qml"
    UI_SCALE_QML="${CMAKE_CURRENT_SOURCE_DIR}/../../meta-bolide/recipes-bolide/bolide-ui/files/UiScale.qml"
    SHELL_UI_SCALE_QML="${CMAKE_CURRENT_SOURCE_DIR}/../src/qml/settings/ShellUiScale.qml"
    THEME_QML="${CMAKE_CURRENT_SOURCE_DIR}/../src/qml/settings/Theme.qml"
    GLANCE_STYLE_QML="${CMAKE_CURRENT_SOURCE_DIR}/../src/qml/GlanceStyle.qml")
add_test(NAME tst_adaptiveui
    COMMAND tst_adaptiveui)
set_tests_properties(tst_adaptiveui PROPERTIES
    ENVIRONMENT "QT_QPA_PLATFORM=offscreen")
