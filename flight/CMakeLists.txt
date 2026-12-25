cmake_minimum_required(VERSION 3.21)
project(flight LANGUAGES CXX)

if(MSVC)
    # Keep the exported game portable to machines without Visual Studio.
    set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreaded" CACHE STRING "" FORCE)
    set(GODOTCPP_USE_STATIC_CPP ON CACHE BOOL "" FORCE)
endif()
set(GODOTCPP_TARGET "template_release" CACHE STRING "")
set(GODOTCPP_BUILD_PROFILE "${CMAKE_CURRENT_SOURCE_DIR}/profile.json" CACHE FILEPATH "")
add_subdirectory(.build/godot-cpp bindings)
add_library(flight SHARED flight.cpp)
target_link_libraries(flight PRIVATE godot-cpp)
target_compile_features(flight PRIVATE cxx_std_17)
set_target_properties(flight PROPERTIES
    RUNTIME_OUTPUT_DIRECTORY "$<1:${CMAKE_CURRENT_SOURCE_DIR}/bin>"
)
