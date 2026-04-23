# Paths to the original projects (set via externalsrc or defaults)
set(LAUNCHER_SRC_DIR "${CMAKE_SOURCE_DIR}/../bolide-launcher/src"
    CACHE PATH "Path to bolide-launcher src/ directory")
set(SETTINGS_SRC_DIR "${CMAKE_SOURCE_DIR}/../bolide-settings/src"
    CACHE PATH "Path to bolide-settings src/ directory")

# Generate D-Bus proxy classes from settings XML
find_program(QDBUSXML2CPP NAMES qdbusxml2cpp-qt5 qdbusxml2cpp)
if(NOT QDBUSXML2CPP)
	message(FATAL_ERROR "qdbusxml2cpp not found")
endif()
add_custom_command(OUTPUT ${CMAKE_CURRENT_BINARY_DIR}/mceiface.h ${CMAKE_CURRENT_BINARY_DIR}/mceiface.cpp
	COMMAND ${QDBUSXML2CPP} -p mceiface.h:mceiface.cpp ${SETTINGS_SRC_DIR}/mce.xml)
add_custom_command(OUTPUT ${CMAKE_CURRENT_BINARY_DIR}/VolumeControl2.h ${CMAKE_CURRENT_BINARY_DIR}/VolumeControl2.cpp
	COMMAND ${QDBUSXML2CPP} -p VolumeControl2.h:VolumeControl2.cpp ${SETTINGS_SRC_DIR}/VolumeControl2.xml)

# Launcher C++ sources
set(LAUNCHER_SRC
	${LAUNCHER_SRC_DIR}/applauncherbackground.cpp
	${LAUNCHER_SRC_DIR}/firstrun.cpp
	${LAUNCHER_SRC_DIR}/gesturefilterarea.cpp
	${LAUNCHER_SRC_DIR}/launcherlocalemanager.cpp
	${LAUNCHER_SRC_DIR}/applauncher.cpp
	${LAUNCHER_SRC_DIR}/notificationsnoozer.cpp
	${LAUNCHER_SRC_DIR}/glanceregistry.cpp)
set(LAUNCHER_HEADERS
	${LAUNCHER_SRC_DIR}/applauncherbackground.h
	${LAUNCHER_SRC_DIR}/firstrun.h
	${LAUNCHER_SRC_DIR}/gesturefilterarea.h
	${LAUNCHER_SRC_DIR}/launcherlocalemanager.h
	${LAUNCHER_SRC_DIR}/applauncher.h
	${LAUNCHER_SRC_DIR}/notificationsnoozer.h
	${LAUNCHER_SRC_DIR}/preloadhelper.h
	${LAUNCHER_SRC_DIR}/glanceregistry.h)

# Settings C++ sources
set(SETTINGS_SRC
	${SETTINGS_SRC_DIR}/sysinfo.cpp
	${SETTINGS_SRC_DIR}/taptowake.cpp
	${SETTINGS_SRC_DIR}/tilttowake.cpp
	${SETTINGS_SRC_DIR}/volumecontrol.cpp)
set(SETTINGS_HEADERS
	${SETTINGS_SRC_DIR}/sysinfo.h
	${SETTINGS_SRC_DIR}/taptowake.h
	${SETTINGS_SRC_DIR}/tilttowake.h
	${SETTINGS_SRC_DIR}/volumecontrol.h)

# Our own main.cpp
set(SHELL_SRC main.cpp)

# Combined QRC (launcher QML + settings QML + our overrides)
find_package(Qt5QuickCompiler)
if(Qt5QuickCompiler_FOUND)
    qtquick_compiler_add_resources(RESOURCES resources.qrc)
else()
    qt5_add_resources(RESOURCES resources.qrc)
endif()

add_executable(bolide-shell
	${SHELL_SRC}
	${LAUNCHER_SRC} ${LAUNCHER_HEADERS}
	${SETTINGS_SRC} ${SETTINGS_HEADERS}
	${RESOURCES}
	${CMAKE_CURRENT_BINARY_DIR}/mceiface.h
	${CMAKE_CURRENT_BINARY_DIR}/mceiface.cpp
	${CMAKE_CURRENT_BINARY_DIR}/VolumeControl2.h
	${CMAKE_CURRENT_BINARY_DIR}/VolumeControl2.cpp)

target_include_directories(bolide-shell PRIVATE
	${LAUNCHER_SRC_DIR}
	${SETTINGS_SRC_DIR}
	${CMAKE_CURRENT_BINARY_DIR})

target_link_libraries(bolide-shell PRIVATE
	Qt5::Quick
	Qt5::WaylandCompositor
	Qt5::DBus
	Qt5::Multimedia
	Mlite5::Mlite5
	Lipstick::Lipstick
	Timed::Timed
	AsteroidApp)

install(TARGETS bolide-shell
	DESTINATION ${CMAKE_INSTALL_BINDIR})

# Install launcher data dirs
install(DIRECTORY ${LAUNCHER_SRC_DIR}/watchfaces
	DESTINATION ${CMAKE_INSTALL_DATADIR}/bolide-launcher)
install(DIRECTORY ${LAUNCHER_SRC_DIR}/watchfaces-img
	DESTINATION ${CMAKE_INSTALL_DATADIR}/bolide-launcher)
install(DIRECTORY ${LAUNCHER_SRC_DIR}/watchfaces-preview
	DESTINATION ${CMAKE_INSTALL_DATADIR}/bolide-launcher)
install(DIRECTORY ${LAUNCHER_SRC_DIR}/applauncher
	DESTINATION ${CMAKE_INSTALL_DATADIR}/bolide-launcher)
install(DIRECTORY ${CMAKE_SOURCE_DIR}/../bolide-launcher/wallpapers
	DESTINATION ${CMAKE_INSTALL_DATADIR}/bolide-launcher)
