FROM nixos/nix:latest

# Enable flakes
RUN echo "experimental-features = nix-command flakes" >> /etc/nix/nix.conf

# 🔴 Required for macOS + QEMU. The sandbox is already off in the base image's nix.conf
# (a second ENV NIX_CONFIG line would replace this one, not add to it).
ENV NIX_CONFIG="filter-syscalls = false"

# Install basic utilities
RUN nix-env -iA nixpkgs.bash nixpkgs.cachix

# Binary cache for cktimg, spicerack and netgen — without it the image build compiles them.
RUN cachix use omarsiwy

WORKDIR /workspace
# osnap7.nix too: shell.nix refers to it (it is only evaluated when a project uses ASAP7).
COPY shell.nix Analog.nix Digital.nix osnap7.nix /workspace/

ENV QT_X11_NO_MITSHM=1

RUN nix-shell --run "echo 'Environment built successfully'"

CMD ["/bin/bash"]
