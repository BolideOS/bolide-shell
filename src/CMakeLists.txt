# Paths to the original projects (set via externalsrc or defaults)
set(LAUNCHER_SRC_DIR "${CMAKE_CURRENT_SOURCE_DIR}"
    CACHE PATH "Path to bolide-shell src/ directory" FORCE)
set(SETTINGS_SRC_DIR "${CMAKE_CURRENT_SOURCE_DIR}"
    CACHE PATH "Path to bolide-settings src/ directory" FORCE)

# Generate D-Bus proxy classes from settings XML
find_program(QDBUSXML2CPP NAMES qdbusxml2cpp-qt5 qdbusxml2cpp)
if(NOT QDBUSXML2CPP)
	message(FATAL_ERROR "qdbusxml2cpp not found")
endif()
add_custom_command(OUTPUT ${CMAKE_CURRENT_BINARY_DIR}/VolumeControl2.h ${CMAKE_CURRENT_BINARY_DIR}/VolumeControl2.cpp
	COMMAND ${QDBUSXML2CPP} -p VolumeControl2.h:VolumeControl2.cpp ${SETTINGS_SRC_DIR}/VolumeControl2.xml)

# Launcher C++ sources
set(LAUNCHER_SRC
	${LAUNCHER_SRC_DIR}/applauncherbackground.cpp
	${LAUNCHER_SRC_DIR}/firstrun.cpp
	${LAUNCHER_SRC_DIR}/gesturefilterarea.cpp
	${LAUNCHER_SRC_DIR}/launcherlocalemanager.cpp
	${LAUNCHER_SRC_DIR}/applauncher.cpp
	${LAUNCHER_SRC_DIR}/glanceregistry.cpp
	${LAUNCHER_SRC_DIR}/notificationsnoozer.cpp)
set(LAUNCHER_HEADERS
	${LAUNCHER_SRC_DIR}/applauncherbackground.h
	${LAUNCHER_SRC_DIR}/firstrun.h
	${LAUNCHER_SRC_DIR}/gesturefilterarea.h
	${LAUNCHER_SRC_DIR}/launcherlocalemanager.h
	${LAUNCHER_SRC_DIR}/applauncher.h
	${LAUNCHER_SRC_DIR}/glanceregistry.h
${LAUNCHER_SRC_DIR}/notificationsnoozer.h)

# Settings C++ sources
set(SETTINGS_SRC
	${SETTINGS_SRC_DIR}/sysinfo.cpp
	${SETTINGS_SRC_DIR}/powerddisplaytransport.cpp
	${SETTINGS_SRC_DIR}/powerdqnameddisplaytransport.cpp
	${SETTINGS_SRC_DIR}/powerddisplayadapter.cpp
	${SETTINGS_SRC_DIR}/fontcatalog.cpp
	${SETTINGS_SRC_DIR}/townsearch.cpp
	${SETTINGS_SRC_DIR}/wallpaperstore.cpp
	${SETTINGS_SRC_DIR}/powerdaudiolease.cpp
	${SETTINGS_SRC_DIR}/volumepreview.cpp
	${SETTINGS_SRC_DIR}/volumecontrolcore.cpp
	${SETTINGS_SRC_DIR}/volumecontrol.cpp
	${SETTINGS_SRC_DIR}/radiocontrol.cpp
	${SETTINGS_SRC_DIR}/musiccontrol.cpp
	${SETTINGS_SRC_DIR}/bluetoothaudiohold.cpp
	${SETTINGS_SRC_DIR}/bluetoothmodel.cpp)
set(SETTINGS_HEADERS
	${SETTINGS_SRC_DIR}/sysinfo.h
	${SETTINGS_SRC_DIR}/powerddisplaytransport.h
	${SETTINGS_SRC_DIR}/powerdqnameddisplaytransport.h
	${SETTINGS_SRC_DIR}/powerddisplayadapter.h
	${SETTINGS_SRC_DIR}/fontcatalog.h
	${SETTINGS_SRC_DIR}/townsearch.h
	${SETTINGS_SRC_DIR}/wallpaperstore.h
	${SETTINGS_SRC_DIR}/powerdaudiolease.h
	${SETTINGS_SRC_DIR}/volumepreview.h
	${SETTINGS_SRC_DIR}/volumecontrolcore.h
	${SETTINGS_SRC_DIR}/volumecontrol.h
	${SETTINGS_SRC_DIR}/radiocontrol.h
	${SETTINGS_SRC_DIR}/musiccontrol.h
	${SETTINGS_SRC_DIR}/bluetoothaudiohold.h
	${SETTINGS_SRC_DIR}/bluetoothmodel.h)

# Our own main.cpp
set(SHELL_SRC
	main.cpp
	fitnessruntimebackend.cpp
	fitnessruntimeadapter.cpp
	fitnessshellhost.cpp)

find_package(BolideFitness 1 CONFIG REQUIRED)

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
	BolideFitness::FitnessRuntime
	AsteroidApp)

install(TARGETS bolide-shell
	DESTINATION ${CMAKE_INSTALL_BINDIR})

# Install launcher data dirs
install(DIRECTORY ${LAUNCHER_SRC_DIR}/watchfaces
	DESTINATION ${CMAKE_INSTALL_DATADIR}/bolide-shell)
install(DIRECTORY ${LAUNCHER_SRC_DIR}/watchfaces-img
	DESTINATION ${CMAKE_INSTALL_DATADIR}/bolide-shell)
install(DIRECTORY ${LAUNCHER_SRC_DIR}/watchfaces-preview
	DESTINATION ${CMAKE_INSTALL_DATADIR}/bolide-shell)
install(DIRECTORY ${LAUNCHER_SRC_DIR}/applauncher
	DESTINATION ${CMAKE_INSTALL_DATADIR}/bolide-shell)
install(DIRECTORY ${CMAKE_SOURCE_DIR}/wallpapers
	DESTINATION ${CMAKE_INSTALL_DATADIR}/bolide-shell)
install(FILES ${CMAKE_SOURCE_DIR}/towns/towns.tsv
	DESTINATION ${CMAKE_INSTALL_DATADIR}/bolide-shell)
