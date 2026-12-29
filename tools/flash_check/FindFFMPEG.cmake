# IRIS asks for FFMPEG the way vcpkg answers (FFMPEG_LIBRARIES). Ubuntu's packages have no such file, so this one
# answers from pkg-config. build_iris.sh puts it on CMAKE_MODULE_PATH.
find_package(PkgConfig REQUIRED)
pkg_check_modules(FFMPEG REQUIRED IMPORTED_TARGET libavformat libavcodec libavutil)
set(FFMPEG_LIBRARIES PkgConfig::FFMPEG)
