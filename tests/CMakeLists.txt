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

add_executable(tst_townsearch
    tst_townsearch.cpp
    ../src/townsearch.cpp
    ../src/townsearch.h)
target_include_directories(tst_townsearch PRIVATE
    ${CMAKE_CURRENT_SOURCE_DIR}/../src)
target_link_libraries(tst_townsearch PRIVATE
    Qt5::Core Qt5::Test)
target_compile_definitions(tst_townsearch PRIVATE
    TOWNS_TSV="${CMAKE_CURRENT_SOURCE_DIR}/../towns/towns.tsv")
add_test(NAME tst_townsearch
    COMMAND tst_townsearch)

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

# The Sound page's volume control, with a stub preview player (the host has
# no QtMultimedia) and fake powerd / PulseAudio services on a private bus.
find_program(QDBUSXML2CPP NAMES qdbusxml2cpp-qt5 qdbusxml2cpp)
if(NOT QDBUSXML2CPP)
    message(FATAL_ERROR "qdbusxml2cpp not found")
endif()
add_custom_command(
    OUTPUT ${CMAKE_CURRENT_BINARY_DIR}/VolumeControl2.h
           ${CMAKE_CURRENT_BINARY_DIR}/VolumeControl2.cpp
    COMMAND ${QDBUSXML2CPP} -p VolumeControl2.h:VolumeControl2.cpp
            ${CMAKE_CURRENT_SOURCE_DIR}/../src/VolumeControl2.xml
    DEPENDS ${CMAKE_CURRENT_SOURCE_DIR}/../src/VolumeControl2.xml)
add_executable(tst_volumecontrol
    tst_volumecontrol.cpp
    ../src/powerdaudiolease.cpp
    ../src/powerdaudiolease.h
    ../src/volumecontrolcore.cpp
    ../src/volumecontrolcore.h
    ../src/volumepreview.h
    ${CMAKE_CURRENT_BINARY_DIR}/VolumeControl2.h
    ${CMAKE_CURRENT_BINARY_DIR}/VolumeControl2.cpp)
target_include_directories(tst_volumecontrol PRIVATE
    ${CMAKE_CURRENT_SOURCE_DIR}/../src
    ${CMAKE_CURRENT_BINARY_DIR})
target_link_libraries(tst_volumecontrol PRIVATE
    Qt5::Core Qt5::DBus Qt5::Test)
if(DBUS_RUN_SESSION)
    add_test(NAME tst_volumecontrol
        COMMAND ${DBUS_RUN_SESSION} -- $<TARGET_FILE:tst_volumecontrol>)
else()
    add_test(NAME tst_volumecontrol
        COMMAND tst_volumecontrol)
endif()

# The shell's VolumeControl replaces lipstick's class of the same name, so its
# size and forwarding are tested on their own.
add_executable(tst_volumecontrolfacade
    tst_volumecontrolfacade.cpp
    ../src/powerdaudiolease.cpp
    ../src/powerdaudiolease.h
    ../src/volumecontrol.cpp
    ../src/volumecontrol.h
    ../src/volumecontrolcore.cpp
    ../src/volumecontrolcore.h
    ../src/volumepreview.h
    ${CMAKE_CURRENT_BINARY_DIR}/VolumeControl2.h
    ${CMAKE_CURRENT_BINARY_DIR}/VolumeControl2.cpp)
target_include_directories(tst_volumecontrolfacade PRIVATE
    ${CMAKE_CURRENT_SOURCE_DIR}/../src
    ${CMAKE_CURRENT_BINARY_DIR})
target_link_libraries(tst_volumecontrolfacade PRIVATE
    Qt5::Core Qt5::DBus Qt5::Test)
if(DBUS_RUN_SESSION)
    add_test(NAME tst_volumecontrolfacade
        COMMAND ${DBUS_RUN_SESSION} -- $<TARGET_FILE:tst_volumecontrolfacade>)
else()
    add_test(NAME tst_volumecontrolfacade
        COMMAND tst_volumecontrolfacade)
endif()

# The quick panel's Wi-Fi / Bluetooth requests, against a fake backend and
# against fake powerd / connman / bluez services on a private bus.
add_executable(tst_radiocontrol
    tst_radiocontrol.cpp
    ../src/radiocontrol.cpp
    ../src/radiocontrol.h)
target_include_directories(tst_radiocontrol PRIVATE
    ${CMAKE_CURRENT_SOURCE_DIR}/../src)
target_link_libraries(tst_radiocontrol PRIVATE
    Qt5::Core Qt5::DBus Qt5::Test)
if(DBUS_RUN_SESSION)
    add_test(NAME tst_radiocontrol
        COMMAND ${DBUS_RUN_SESSION} -- $<TARGET_FILE:tst_radiocontrol>)
else()
    add_test(NAME tst_radiocontrol
        COMMAND tst_radiocontrol)
endif()

# The quick panel's now-playing control, against a fake Songs service on a
# private session bus.
add_executable(tst_musiccontrol
    tst_musiccontrol.cpp
    ../src/musiccontrol.cpp
    ../src/musiccontrol.h)
target_include_directories(tst_musiccontrol PRIVATE
    ${CMAKE_CURRENT_SOURCE_DIR}/../src)
target_link_libraries(tst_musiccontrol PRIVATE
    Qt5::Core Qt5::DBus Qt5::Test)
if(DBUS_RUN_SESSION)
    add_test(NAME tst_musiccontrol
        COMMAND ${DBUS_RUN_SESSION} -- $<TARGET_FILE:tst_musiccontrol>)
else()
    add_test(NAME tst_musiccontrol
        COMMAND tst_musiccontrol)
endif()

# The Bluetooth page and quick panel tile's asynchronous BlueZ model, against
# a fake org.bluez on a private session bus.
add_executable(tst_bluetoothmodel
    tst_bluetoothmodel.cpp
    ../src/bluetoothaudiohold.cpp
    ../src/bluetoothaudiohold.h
    ../src/bluetoothmodel.cpp
    ../src/bluetoothmodel.h
    ../src/powerdaudiolease.cpp
    ../src/powerdaudiolease.h)
target_include_directories(tst_bluetoothmodel PRIVATE
    ${CMAKE_CURRENT_SOURCE_DIR}/../src)
target_link_libraries(tst_bluetoothmodel PRIVATE
    Qt5::Core Qt5::DBus Qt5::Test)
if(DBUS_RUN_SESSION)
    add_test(NAME tst_bluetoothmodel
        COMMAND ${DBUS_RUN_SESSION} -- $<TARGET_FILE:tst_bluetoothmodel>)
else()
    add_test(NAME tst_bluetoothmodel
        COMMAND tst_bluetoothmodel)
endif()

add_executable(tst_adaptiveui
    tst_adaptiveui.cpp
    ../src/fontcatalog.cpp
    ../src/fontcatalog.h
    ../src/wallpaperstore.cpp
    ../src/wallpaperstore.h
    ../src/townsearch.cpp
    ../src/townsearch.h
    ../src/gesturefilterarea.cpp
    ../src/gesturefilterarea.h
    ../src/resources.qrc)
set_target_properties(tst_adaptiveui PROPERTIES AUTORCC ON)
target_include_directories(tst_adaptiveui PRIVATE
    ${CMAKE_CURRENT_SOURCE_DIR}/../src)
target_link_libraries(tst_adaptiveui PRIVATE
    Qt5::Qml Qt5::Quick Qt5::Gui Qt5::Test)
# The shared UI and theme modules, under the names they are installed by.
file(MAKE_DIRECTORY ${CMAKE_CURRENT_BINARY_DIR}/qml/org/bolide)
execute_process(COMMAND ${CMAKE_COMMAND} -E create_symlink
    ${CMAKE_CURRENT_SOURCE_DIR}/../../meta-bolide/recipes-bolide/bolide-ui/files
    ${CMAKE_CURRENT_BINARY_DIR}/qml/org/bolide/ui)
execute_process(COMMAND ${CMAKE_COMMAND} -E create_symlink
    ${CMAKE_CURRENT_SOURCE_DIR}/../../meta-bolide/recipes-bolide/bolide-ui/theme
    ${CMAKE_CURRENT_BINARY_DIR}/qml/org/bolide/theme)
target_compile_definitions(tst_adaptiveui PRIVATE
    ADAPTIVE_QML_TEST="${CMAKE_CURRENT_SOURCE_DIR}/tst_adaptive_ui.qml"
    STRIDE_WATCHFACE_QML="${CMAKE_CURRENT_SOURCE_DIR}/../src/watchfaces/020-stride.qml"
    LOWPOWER_WATCHFACE_QML="${CMAKE_CURRENT_SOURCE_DIR}/../src/watchfaces/023-lowpower.qml"
    TOWNS_TSV="${CMAKE_CURRENT_SOURCE_DIR}/../towns/towns.tsv"
    SHELL_WALLPAPERS_DIR="${CMAKE_CURRENT_SOURCE_DIR}/../wallpapers"
    MOCK_FITNESS_VIEW="${CMAKE_CURRENT_SOURCE_DIR}/mock_fitness_view.qml"
    SETTINGS_MAIN_QML="${CMAKE_CURRENT_SOURCE_DIR}/../src/qml/settings/main.qml"
    STANDALONE_WALLPAPER_QML_DIR="${CMAKE_CURRENT_SOURCE_DIR}/../../bolide-settings/src/qml"
    PROFILE_EDIT_QML="${CMAKE_CURRENT_SOURCE_DIR}/../src/qml/settings/ProfileEditPage.qml"
    AUTOMATION_EDIT_QML="${CMAKE_CURRENT_SOURCE_DIR}/../src/qml/settings/AutomationEditPage.qml"
    SHELL_MOCK_QML_DIR="${CMAKE_CURRENT_SOURCE_DIR}/../../bolide-settings/tests/mock-qml"
    SHELL_TEST_QML_DIR="${CMAKE_CURRENT_BINARY_DIR}/qml"
    SHELL_UI_SCALE_QML="${CMAKE_CURRENT_SOURCE_DIR}/../src/qml/settings/ShellUiScale.qml"
    GLANCE_STYLE_QML="${CMAKE_CURRENT_SOURCE_DIR}/../src/qml/GlanceStyle.qml")
add_test(NAME tst_adaptiveui
    COMMAND tst_adaptiveui)
set_tests_properties(tst_adaptiveui PROPERTIES
    ENVIRONMENT "QT_QPA_PLATFORM=offscreen")

# The watchfaces that load parts from the shell's resources.
find_package(Qt5 COMPONENTS QuickTest REQUIRED)
add_executable(tst_watchfaces
    tst_watchfaces.cpp
    ../src/resources.qrc)
set_target_properties(tst_watchfaces PROPERTIES AUTORCC ON)
target_link_libraries(tst_watchfaces PRIVATE Qt5::Quick Qt5::QuickTest)
add_test(NAME tst_watchfaces
    COMMAND tst_watchfaces
        -input ${CMAKE_CURRENT_SOURCE_DIR}/tst_watchfaces.qml
        -import ${CMAKE_CURRENT_SOURCE_DIR}/mock-qml-powerui)
set_tests_properties(tst_watchfaces PROPERTIES
    ENVIRONMENT "QT_QPA_PLATFORM=offscreen")
