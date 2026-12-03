# 2026-11-19 v1.1.45：MNN JNI 桥接类禁止混淆/改名。
# native 层（JNI_OnLoad + RegisterNatives）按 com/sunny/clean_tide/MnnBridge 找类，
# R8 一旦改名/合并类，RegisterNatives 的 FindClass 会失败，库直接加载不了。
-keep class com.sunny.clean_tide.MnnBridge { *; }
