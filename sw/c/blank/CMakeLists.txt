add_executable(blank blank.S)

add_custom_command(
  TARGET blank POST_BUILD
  COMMAND ${CMAKE_OBJCOPY} -O binary "$<TARGET_FILE:blank>" "$<TARGET_FILE:blank>.bin"
  VERBATIM)
