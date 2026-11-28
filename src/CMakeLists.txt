
add_executable(metalinfo
  main.mm
  table.cc
  table.h
)

target_compile_options(metalinfo PUBLIC "-fobjc-arc")

target_link_libraries(metalinfo
  PUBLIC
  "-framework Foundation"
  "-framework Metal"
)

target_compile_options(metalinfo PRIVATE "-Wno-deprecated-declarations")

include(GNUInstallDirs)
install(TARGETS metalinfo RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR})
