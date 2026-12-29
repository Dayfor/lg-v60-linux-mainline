cmake_minimum_required(VERSION 3.16)
project(v60-shell LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(Qt6 REQUIRED COMPONENTS Core Gui Quick Qml)
qt_standard_project_setup(REQUIRES 6.5)

qt_add_executable(v60-shell
    src/main.cpp
)

set_source_files_properties(qml/Theme.qml PROPERTIES QT_QML_SINGLETON_TYPE TRUE)

qt_add_qml_module(v60-shell
    URI V60Shell
    VERSION 1.0
    QML_FILES
        qml/Main.qml
        qml/Theme.qml
        qml/SystemBar.qml
        qml/NavBar.qml
        qml/LockScreen.qml
        qml/HomeScreen.qml
        qml/WidgetCard.qml
        qml/WidgetsSheet.qml
        qml/AppDrawer.qml
        qml/SettingsView.qml
        qml/QuickShade.qml
        qml/VolumePanel.qml
        qml/PowerMenu.qml
        qml/TaskSwitcher.qml
        qml/AodScreen.qml
    RESOURCES
        qml/qmldir
)

target_link_libraries(v60-shell PRIVATE
    Qt6::Core
    Qt6::Gui
    Qt6::Quick
    Qt6::Qml
)
