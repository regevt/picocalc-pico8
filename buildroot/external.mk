include $(sort $(wildcard $(BR2_EXTERNAL_PICOCALC_PATH)/package/*/*.mk))

# Buildroot's sdl2.mk hard-codes --disable-video-rpi since rpi-userland was removed.
# Re-enable SDL2's dispmanx ("rpi") video backend: PICO-8 draws through it.
# (configure takes the last of conflicting options; the ordering dependency on
# rpi-userland-legacy comes from SDL2_OPENGLES -> virtual package libgles.)
ifeq ($(BR2_PACKAGE_RPI_USERLAND_LEGACY)$(BR2_PACKAGE_SDL2),yy)
SDL2_CONF_OPTS += --enable-video-rpi
endif
