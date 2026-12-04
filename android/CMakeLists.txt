cmake_minimum_required(VERSION 3.22.1)
project("dn_calendar" C CXX)

# libdn_calendar.so: the bridge Dart opens by this name
# (lib/src/dn_calendar_bindings.dart) and DnCalendarPlugin.kt loads.
add_library(dn_calendar SHARED
    src/main/cpp/dn_calendar_bridge.cpp
)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_library(log-lib log)

target_link_libraries(dn_calendar
    ${log-lib}
)

# 16 KB page alignment, required by Google Play on Android 15 and later.
target_link_options(dn_calendar PRIVATE "-Wl,-z,max-page-size=16384")
