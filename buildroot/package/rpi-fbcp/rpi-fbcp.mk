################################################################################
#
# rpi-fbcp
#
################################################################################

# From Guillermo Amaral's PicoPi Buildroot fork (github.com/gamaral/rpi-buildroot,
# branch picopi), bumped to the upstream commit that adds the MIT LICENSE file.
RPI_FBCP_VERSION = af8d32246c23cb23e4030e6588668a14341f5ddc
RPI_FBCP_SITE = $(call github,tasanakorn,rpi-fbcp,$(RPI_FBCP_VERSION))
RPI_FBCP_LICENSE = MIT
RPI_FBCP_LICENSE_FILES = LICENSE
RPI_FBCP_DEPENDENCIES = rpi-userland-legacy
# Upstream declares cmake_minimum_required(2.8), which CMake >= 4 rejects
RPI_FBCP_CONF_OPTS = -DCMAKE_POLICY_VERSION_MINIMUM=3.5

$(eval $(cmake-package))
