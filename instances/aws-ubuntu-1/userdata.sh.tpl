#!/bin/bash
# User data script for Ubuntu EC2 instance
# Creates user with SSH access
# Installs zsh, vim, miniconda, docker, and configures S3 access

set -e

# User to create
USERNAME="${username}"

# Logging
LOGFILE="/var/log/userdata-script.log"
exec > >(tee -a "$LOGFILE") 2>&1
echo "Starting userdata script at $(date) for user: $USERNAME"

# Create user if it doesn't exist
if ! id -u "$USERNAME" > /dev/null 2>&1; then
    echo "Creating user $USERNAME..."
    useradd -m -s /bin/bash -G sudo "$USERNAME"
else
    echo "User $USERNAME already exists"
fi

# Set up SSH credentials if public key provided
if [ -n "${ssh_public_key}" ] && [ "${ssh_public_key}" != "" ]; then
    echo "Setting up SSH credentials for $USERNAME..."
    ssh_dir="/home/$USERNAME/.ssh"
    mkdir -p "$ssh_dir"
    echo "${ssh_public_key}" >> "$ssh_dir/authorized_keys"
    chmod 700 "$ssh_dir"
    chmod 600 "$ssh_dir/authorized_keys"
    chown -R "$USERNAME:$USERNAME" "$ssh_dir"
    echo "SSH public key added successfully"
fi

# Allow passwordless sudo for the user
echo "$USERNAME ALL=(ALL) NOPASSWD:ALL" | tee /etc/sudoers.d/90-$USERNAME > /dev/null

# Update system packages
echo "Updating system packages..."
apt-get update -y
apt-get upgrade -y

# Install basic utilities
echo "Installing basic utilities..."
apt-get install -y \
    curl \
    wget \
    git \
    build-essential \
    software-properties-common \
    ca-certificates \
    gnupg \
    lsb-release \
    unzip

# Install vim
echo "Installing vim..."
apt-get install -y vim

# Install zsh
echo "Installing zsh..."
apt-get install -y zsh

# Install oh-my-zsh for the user
echo "Installing oh-my-zsh for $USERNAME..."
sudo -u "$USERNAME" sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)" "" --unattended

# Set zsh as default shell for the user
echo "Setting zsh as default shell..."
chsh -s $(which zsh) "$USERNAME"

# Install Docker
echo "Installing Docker..."
# Add Docker's official GPG key
install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/ubuntu/gpg | gpg --dearmor -o /etc/apt/keyrings/docker.gpg
chmod a+r /etc/apt/keyrings/docker.gpg

# Ensure fuse allows allow_other (needed for s3fs)
if grep -q '^#\s*user_allow_other' /etc/fuse.conf; then
    sed -i 's/^#\s*user_allow_other/user_allow_other/' /etc/fuse.conf
elif ! grep -q '^user_allow_other' /etc/fuse.conf; then
    echo 'user_allow_other' >> /etc/fuse.conf
fi

# Add Docker repository
echo \
  "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/ubuntu \
  $(lsb_release -cs) stable" | tee /etc/apt/sources.list.d/docker.list > /dev/null

# Install Docker Engine
apt-get update -y
apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

# Add user to docker group
usermod -aG docker "$USERNAME"

# Enable and start Docker service
systemctl enable docker
systemctl start docker

echo "Docker installed successfully"

# Install Miniconda
echo "Installing Miniconda..."
MINICONDA_VERSION="latest"
MINICONDA_INSTALLER="Miniconda3-$${MINICONDA_VERSION}-Linux-x86_64.sh"
MINICONDA_URL="https://repo.anaconda.com/miniconda/$MINICONDA_INSTALLER"

# Download and install for the user
sudo -u "$USERNAME" bash -c "
cd /home/$USERNAME
wget -q $MINICONDA_URL -O miniconda.sh
bash miniconda.sh -b -p /home/$USERNAME/miniconda3
rm miniconda.sh

# Initialize conda for bash and zsh
/home/$USERNAME/miniconda3/bin/conda init bash
/home/$USERNAME/miniconda3/bin/conda init zsh
"

echo "Miniconda installed successfully"

# Install AWS CLI v2
echo "Installing AWS CLI v2..."
cd /tmp
curl "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o "awscliv2.zip"
unzip -q awscliv2.zip
./aws/install
rm -rf aws awscliv2.zip

echo "AWS CLI installed successfully"

# Install s3fs-fuse for S3 bucket mounting (if bucket name is provided)
if [ -n "${s3_bucket_name}" ] && [ "${s3_bucket_name}" != "" ]; then
    echo "Installing s3fs-fuse for S3 bucket mounting..."
    apt-get install -y s3fs

    # Create mount point
    mount_point="/mnt/${s3_bucket_name}"
    mkdir -p "$mount_point"
    chown "$USERNAME:$USERNAME" "$mount_point"

    # Create a mount script stored under /usr/local/bin so it survives accidental deletions
    cat > /usr/local/bin/mount-s3.sh <<'EOF'
#!/bin/bash
# Script to mount S3 bucket using s3fs
# The IAM role attached to the instance provides credentials

BUCKET_NAME="${s3_bucket_name}"
MOUNT_POINT="/mnt/${s3_bucket_name}"

if [ -z "$BUCKET_NAME" ]; then
    echo "No bucket name provided"
    exit 1
fi

# Mount the S3 bucket using IAM role credentials
s3fs $BUCKET_NAME $MOUNT_POINT -o iam_role=auto -o allow_other -o use_cache=/tmp/s3fs

if [ $? -eq 0 ]; then
    echo "S3 bucket $BUCKET_NAME mounted successfully at $MOUNT_POINT"
else
    echo "Failed to mount S3 bucket $BUCKET_NAME"
    exit 1
fi
EOF

    chmod 755 /usr/local/bin/mount-s3.sh
    chown root:root /usr/local/bin/mount-s3.sh

    # Create systemd service for auto-mounting S3 on boot
    cat > /etc/systemd/system/s3-mount.service <<EOF
[Unit]
Description=Mount S3 bucket using s3fs
After=network-online.target cloud-init.service cloud-final.service
Wants=network-online.target
Requires=network-online.target

[Service]
Type=oneshot
ExecStart=/usr/local/bin/mount-s3.sh
RemainAfterExit=yes
User=root
Restart=on-failure
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF

    # Enable and start the service
    systemctl daemon-reload
    systemctl enable s3-mount.service
    systemctl start s3-mount.service

    # Save bucket name to a file for reference
    echo "${s3_bucket_name}" > /home/$USERNAME/s3-bucket-name.txt
    chown $USERNAME:$USERNAME /home/$USERNAME/s3-bucket-name.txt

    echo "S3 bucket ${s3_bucket_name} configuration completed"
fi

echo "Userdata script completed successfully at $(date)"
