cmake_minimum_required(VERSION 3.16)
project(phoneguard LANGUAGES CXX)

add_library(phoneguard SHARED scanner.cpp napi_init.cpp)
target_compile_features(phoneguard PRIVATE cxx_std_17)
target_compile_options(phoneguard PRIVATE -O3 -fexceptions -Wall -Wextra)
target_link_libraries(phoneguard PRIVATE libace_napi.z.so)
