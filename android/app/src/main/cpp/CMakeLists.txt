cmake_minimum_required(VERSION 3.22.1)

project(mnn_bridge)

# MNN 3.6.2 预编译库（arm64 / armv7 各一套，已放 jniLibs，这里按 ABI 引入).
set(MNN_ROOT ${CMAKE_CURRENT_SOURCE_DIR}/../jniLibs/${ANDROID_ABI})
add_library(MNN SHARED IMPORTED)
set_target_properties(MNN PROPERTIES IMPORTED_LOCATION ${MNN_ROOT}/libMNN.so)

# JNI 桥接层：Kotlin <-> MNN C++ API
add_library(mnn_bridge SHARED mnn_bridge.cpp)

target_include_directories(mnn_bridge PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/include)

find_library(log-lib log)

target_link_libraries(
        mnn_bridge
        MNN
        ${log-lib}
)
