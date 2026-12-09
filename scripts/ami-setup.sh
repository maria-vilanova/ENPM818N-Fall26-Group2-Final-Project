#!/bin/bash

set -Eeuo pipefail

# Record installation output
exec > >(tee -a /var/log/enpm818n-ami-setup.log) 2>&1

trap 'echo "AMI installation failed at line $LINENO"' ERR

export PATH="/snap/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
export DEBIAN_FRONTEND=noninteractive

APP_REPOSITORY="https://github.com/khilmanoj/818N-E_Commerce_Application.git"
APP_COMMIT="f1d037cb1b8f2d6de2e7458b483a573821129be2"
WEB_ROOT="/var/www/html"
APP_SOURCE="/opt/enpm818n-application"

echo "Starting ENPM818N AMI preparation"

# Update package metadata and install required software
apt-get update

apt-get install -y \
    apache2 \
    php \
    libapache2-mod-php \
    php-mysql \
    mysql-client \
    stress-ng \
    git \
    curl \
    ca-certificates \
    jq

# Install AWS RDS TLS certificate bundle
install -d -o root -g www-data -m 0750 /etc/enpm818n
install -d -o root -g root -m 0755 /etc/enpm818n/certs
curl --fail --silent --show-error --location \
    https://truststore.pki.rds.amazonaws.com/global/global-bundle.pem \
    -o /etc/enpm818n/certs/global-bundle.pem
chown root:root /etc/enpm818n/certs/global-bundle.pem
chmod 644 /etc/enpm818n/certs/global-bundle.pem
test -s /etc/enpm818n/certs/global-bundle.pem
sudo -u www-data test -r /etc/enpm818n/certs/global-bundle.pem
# Install AWS CLI via Ubuntu snap if not already present
if ! command -v aws >/dev/null 2>&1; then
  snap install aws-cli --classic
fi

# Download the professor's application
git clone "$APP_REPOSITORY" "$APP_SOURCE"

# Use the exact application version selected for this project
git -C "$APP_SOURCE" checkout --detach "$APP_COMMIT"

# Verify required application files
test -f "$APP_SOURCE/index.php"
test -f "$APP_SOURCE/includes/connect.php"
test -f "$APP_SOURCE/Database/ecommerce_1.sql"

# Retrieve RDS credentials from AWS Secrets Manager
SECRET_JSON=$(aws secretsmanager get-secret-value \
  --region "${region}" \
  --secret-id "${secret_arn}" \
  --query SecretString \
  --output text)

DB_USER=$(echo "$SECRET_JSON" | jq -r .username)
DB_PASS=$(echo "$SECRET_JSON" | jq -r .password)

# Preserve the database initialization script outside the web root
install -d -m 0750 /opt/enpm818n/database

install -m 0640 \
    "$APP_SOURCE/Database/ecommerce_1.sql" \
    /opt/enpm818n/database/ecommerce_1.sql

# Remove the default Apache landing page
rm -f "$WEB_ROOT/index.html"

# Deploy the application
cp -a "$APP_SOURCE/." "$WEB_ROOT/"

# Remove repository metadata and database files from the web root
rm -rf "$WEB_ROOT/.git"
rm -rf "$WEB_ROOT/Database"
rm -f "$WEB_ROOT/README.md"

# Set up runtime database settings for application
PHP_PASS=$(printf '%s' "$DB_PASS" | sed "s/\\\\/\\\\\\\\/g; s/'/\\\\'/g")
mkdir -p /etc/enpm818n
install -o root -g www-data -m 0640 /dev/null /etc/enpm818n/database.php
cat << EOF > /etc/enpm818n/database.php
<?php

return [
    'host'     => '${db_host}',
    'port'     => ${db_port},
    'database' => '${db_name}',
    'username' => '$DB_USER',
    'password' => '$PHP_PASS',
];
EOF

# Configure Apache to prioritize PHP
cat > /etc/apache2/mods-available/dir.conf <<'EOF'
<IfModule mod_dir.c>
    DirectoryIndex index.php index.html index.cgi index.pl index.xhtml index.htm
</IfModule>
EOF

# Configure the application to use runtime database settings
cat > "$WEB_ROOT/includes/connect.php" <<'EOF'
<?php

mysqli_report(MYSQLI_REPORT_ERROR | MYSQLI_REPORT_STRICT);

$config = '/etc/enpm818n/database.php';

if (!is_readable($config)) {
    http_response_code(503);
    exit('Database configuration unavailable.');
}

$db = require $config;

try {
    $con = mysqli_init();
    $con->options(MYSQLI_OPT_SSL_VERIFY_SERVER_CERT, true);
    $con->ssl_set(
        null,
        null,
        '/etc/enpm818n/certs/global-bundle.pem',
        null,
        null
    );
    $con->real_connect(
        $db['host'],
        $db['username'],
        $db['password'],
        $db['database'],
        $db['port'],
        null,
        MYSQLI_CLIENT_SSL
    );

    $con->set_charset('utf8mb4');

} catch (mysqli_sql_exception $e) {
    error_log('Application database connection failed.');
    http_response_code(503);
    exit('Database connection unavailable.');
}
EOF

# Prepare a protected directory for runtime database configuration
install -d -o root -g www-data -m 0750 /etc/enpm818n

# Patch getIPAddress() to extract only the first client IP from X-Forwarded-For
php -r '
$file = "/var/www/html/functions/common_functions.php";
$code = file_get_contents($file);
$search = "\$ip = \$_SERVER[\x27HTTP_X_FORWARDED_FOR\x27];";
$replace = "\$ipList = explode(\x27,\x27, \$_SERVER[\x27HTTP_X_FORWARDED_FOR\x27]); \$ip = trim(\$ipList[0]);";
$updated = str_replace($search, $replace, $code, $count);
if ($count !== 1) {
    fwrite(STDERR, "Failed to patch getIPAddress() in $file\n");
    exit(1);
}
file_put_contents($file, $updated);
'

# Configure application file permissions
chown -R root:www-data "$WEB_ROOT"

find "$WEB_ROOT" -type d -exec chmod 755 {} \;
find "$WEB_ROOT" -type f -exec chmod 644 {} \;

# Make sure web server can write to user images directory
chown -R www-data:www-data "$WEB_ROOT/users_area/user_images"
chmod -R 755 "$WEB_ROOT/users_area/user_images"

# Create a database-independent ALB health check
cat > "$WEB_ROOT/health.php" <<'EOF'
<?php

http_response_code(200);
header('Content-Type: text/plain');
echo "OK\n";
EOF

# Safely initialize the database schema & initial data from the Database/ subfolder once
# Also alter 'card_details' table to use a composite primary key
CNF_PASS=$(printf '%s' "$DB_PASS" | sed 's/\\/\\\\/g; s/"/\\"/g')
install -o root -g root -m 0600 /dev/null /root/.my.cnf
cat <<EOF > /root/.my.cnf
[client]
host=${db_host}
user=$DB_USER
password="$CNF_PASS"
ssl-mode=VERIFY_IDENTITY
ssl-ca=/etc/enpm818n/certs/global-bundle.pem
EOF
chmod 600 /root/.my.cnf

SCHEMA_FILE="/opt/enpm818n/database/ecommerce_1.sql"

if [ -f "$SCHEMA_FILE" ]; then
  mysql --defaults-extra-file=/root/.my.cnf "${db_name}" <<'EOSQL'
SELECT GET_LOCK('ecommerce_1_schema_init', 300);
EOSQL

  INIT_DONE=$(mysql --defaults-extra-file=/root/.my.cnf -N -s "${db_name}" \
    -e "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema='${db_name}' AND table_name='_schema_initialized';")

  if [ "$INIT_DONE" -eq 0 ]; then
    mysql --defaults-extra-file=/root/.my.cnf "${db_name}" < "$SCHEMA_FILE"
    mysql --defaults-extra-file=/root/.my.cnf "${db_name}" \
      -e "ALTER TABLE \`card_details\` DROP PRIMARY KEY, ADD PRIMARY KEY (\`product_id\`, \`ip_address\`);"
    mysql --defaults-extra-file=/root/.my.cnf "${db_name}" \
      -e "CREATE TABLE _schema_initialized (initialized_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP);"
  fi

  mysql --defaults-extra-file=/root/.my.cnf "${db_name}" <<'EOSQL'
SELECT RELEASE_LOCK('ecommerce_1_schema_init');
EOSQL
else
  echo "WARNING: SQL file not found at $SCHEMA_FILE" >&2
fi

rm -f /root/.my.cnf

# Enable and start Apache
apache2ctl configtest
systemctl enable apache2
systemctl restart apache2

# Verify required software and application files
systemctl is-active --quiet apache2

php --version
php -m | grep -Fx mysqli

mysql --version
stress-ng --version

test -f "$WEB_ROOT/index.php"
test -f "$WEB_ROOT/includes/connect.php"
test -f /opt/enpm818n/database/ecommerce_1.sql
test ! -d "$WEB_ROOT/Database"
test ! -d "$WEB_ROOT/.git"

# Verify PHP syntax
php -l "$WEB_ROOT/index.php"
php -l "$WEB_ROOT/includes/connect.php"
php -l "$WEB_ROOT/functions/common_functions.php"
php -l "$WEB_ROOT/health.php"

# Verify Apache can process PHP requests
HEALTH_RESPONSE="$(curl --fail --silent --show-error \
    http://127.0.0.1/health.php)"

test "$HEALTH_RESPONSE" = "OK"

# Verify encrypted PHP database connectivity
TLS_RESULT=$(sudo -u www-data php -r '
require "/var/www/html/includes/connect.php";
foreach (["Ssl_version", "Ssl_cipher"] as $v) {
    $r = $con->query("SHOW SESSION STATUS LIKE \"$v\"");
    $row = $r->fetch_assoc();
    if (empty($row["Value"])) {
        exit(1);
    }
    echo $row["Variable_name"] . ": " . $row["Value"] . PHP_EOL;
}
echo "TLS_VERIFICATION_PASSED" . PHP_EOL;
')
printf '%s\n' "$TLS_RESULT"
printf '%s\n' "$TLS_RESULT" | grep -Fxq "TLS_VERIFICATION_PASSED"
# Record successful completion
install -d -m 0755 /var/lib/enpm818n

touch /var/lib/enpm818n/ami-setup-complete

echo "ENPM818N AMI preparation completed successfully"
