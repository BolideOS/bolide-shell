cmake_minimum_required(VERSION 3.10.0)

project(bolide-shell
	VERSION 0.1.0
	DESCRIPTION "BolideOS combined shell (launcher + settings in one process)")

option(BUILD_TESTS "Configure the host-only bolide-shell unit tests" OFF)

if(BUILD_TESTS)
	find_package(Qt5 COMPONENTS Core DBus Test REQUIRED)
	enable_testing()
	add_subdirectory(tests)
else()
	find_package(ECM REQUIRED NO_MODULE)
	find_package(AsteroidApp REQUIRED)

	set(CMAKE_MODULE_PATH ${ECM_MODULE_PATH} ${ASTEROID_MODULE_PATH})

	include(FeatureSummary)
	include(GNUInstallDirs)
	include(ECMFindQmlModule)
	include(AsteroidCMakeSettings)

	# Launcher deps
	find_package(Qt5 COMPONENTS Quick WaylandCompositor DBus Multimedia REQUIRED)
	find_package(Mlite5 REQUIRED)
	find_package(Lipstick REQUIRED)
	find_package(Timed REQUIRED)
	# Settings deps

	ecm_find_qmlmodule(org.nemomobile.calendar 1.0)
	ecm_find_qmlmodule(org.nemomobile.systemsettings 1.0)
	ecm_find_qmlmodule(Nemo.DBus 2.0)
	ecm_find_qmlmodule(Nemo.Configuration 1.0)
	ecm_find_qmlmodule(Nemo.Time 1.0)
	ecm_find_qmlmodule(Nemo.Ngf 1.0)
	ecm_find_qmlmodule(Qt.labs.folderlistmodel 2.1)

	add_subdirectory(src)

	feature_summary(WHAT ALL FATAL_ON_MISSING_REQUIRED_PACKAGES)
endif()
