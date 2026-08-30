#!/bin/bash
set -e

echo "=== Perfect World 1.7.2 Server Entrypoint ==="
echo "MySQL: ${MYSQL_HOST}:${MYSQL_PORT}/${MYSQL_DB}"
echo "GM User: ${GM_USER:-not set}"
echo "Class Mask: ${CLASS_MASK:-8671}"

# --- Wait for MySQL ---
echo ""
echo "Waiting for MySQL at ${MYSQL_HOST}:${MYSQL_PORT}..."
for i in $(seq 1 30); do
    if mysql -h "${MYSQL_HOST}" -P "${MYSQL_PORT}" -u "${MYSQL_USER}" -p"${MYSQL_PASS}" -e "SELECT 1" &>/dev/null; then
        echo "MySQL is ready."
        break
    fi
    if [ "$i" -eq 30 ]; then
        echo "ERROR: MySQL did not become ready after 30 seconds."
        exit 1
    fi
    sleep 1
done

# --- Import SQL schema if database is empty ---
echo ""
echo "Checking database schema..."
TABLE_COUNT=$(mysql -h "${MYSQL_HOST}" -P "${MYSQL_PORT}" -u "${MYSQL_USER}" -p"${MYSQL_PASS}" -N -e "USE ${MYSQL_DB}; SHOW TABLES;" 2>/dev/null | wc -l)
if [ "$TABLE_COUNT" -eq 0 ]; then
    echo "Importing pw.sql schema..."
    mysql -h "${MYSQL_HOST}" -P "${MYSQL_PORT}" -u "${MYSQL_USER}" -p"${MYSQL_PASS}" ${MYSQL_DB} < /docker-entrypoint-initdb.d/pw.sql
    echo "Schema imported."
else
    echo "Database already has ${TABLE_COUNT} tables. Skipping import."
fi

# --- GM Setup ---
if [ -n "${GM_USER}" ]; then
    echo ""
    echo "Setting up GM account for: ${GM_USER}"
    
    # Check if user already exists
    USERID=$(mysql -h "${MYSQL_HOST}" -P "${MYSQL_PORT}" -u "${MYSQL_USER}" -p"${MYSQL_PASS}" -N -e \
        "USE ${MYSQL_DB}; SELECT userid FROM user WHERE name='${GM_USER}';" 2>/dev/null | head -1)
    
    if [ -z "$USERID" ]; then
        echo "User '${GM_USER}' not found in database."
        echo "Please register the account through the game client first, then re-run with GM_USER set."
        echo "Alternatively, manually run: CALL addGM(<userid>, 1) in MySQL after registering."
    else
        # Check if already GM
        AUTH_COUNT=$(mysql -h "${MYSQL_HOST}" -P "${MYSQL_PORT}" -u "${MYSQL_USER}" -p"${MYSQL_PASS}" -N -e \
            "USE ${MYSQL_DB}; SELECT COUNT(*) FROM auth WHERE userid=${USERID} AND zoneid=1;" 2>/dev/null)
        
        if [ "$AUTH_COUNT" -eq 0 ]; then
            echo "Granting GM privileges to user ID ${USERID}..."
            mysql -h "${MYSQL_HOST}" -P "${MYSQL_PORT}" -u "${MYSQL_USER}" -p"${MYSQL_PASS}" -e \
                "USE ${MYSQL_DB}; CALL addGM(${USERID}, 1);"
            echo "GM privileges granted."
        else
            echo "User already has GM privileges (${AUTH_COUNT} auth entries)."
        fi
    fi
fi

# --- Apply Class Mask Override (if different from baked-in value) ---
if [ -n "${CLASS_MASK}" ] && [ "${CLASS_MASK}" != "8671" ]; then
    echo ""
    echo "Applying custom class mask: ${CLASS_MASK}"
    sed -i "s/^allow_login_class_mask.*/allow_login_class_mask = ${CLASS_MASK}/" /home/gamed/ptemplate.conf
fi

# --- Start All Services ---
echo ""
echo "=========================================="
echo " Starting Perfect World Server Services"
echo "=========================================="

mkdir -p /home/logs

echo "[1/9] Starting Log Service..."
cd /home/logservice && ./logservice logservice.conf > /home/logs/logservice.log 2>&1 &
sleep 1

echo "[2/9] Starting Auth Server (gauthd)..."
cd /home/gauthd && ./gauthd gamesys.conf > /home/logs/gauthd.log 2>&1 &
sleep 1

echo "[3/9] Starting Unique Name Service..."
cd /home/uniquenamed && ./uniquenamed gamesys.conf > /home/logs/uniquenamed.log 2>&1 &
sleep 1

echo "[4/9] Starting Database Server (gamedbd)..."
cd /home/gamedbd && ./gamedbd gamesys.conf > /home/logs/gamedbd.log 2>&1 &
sleep 2

echo "[5/9] Starting Anti-Cheat Service (gacd)..."
cd /home/gacd && ./gacd gamesys.conf > /home/logs/gacd.log 2>&1 &
sleep 1

echo "[6/9] Starting Faction Service (gfactiond)..."
cd /home/gfactiond && ./gfactiond gamesys.conf > /home/logs/gfactiond.log 2>&1 &
sleep 1

echo "[7/9] Starting Delivery Service (gdeliveryd)..."
cd /home/gdeliveryd && ./gdeliveryd gamesys.conf > /home/logs/gdeliveryd.log 2>&1 &
sleep 1

echo "[8/9] Starting Link Services (glinkd x3)..."
cd /home/glinkd && ./glinkd gamesys.conf 1 >> /home/logs/glink1.log 2>&1 &
cd /home/glinkd && ./glinkd gamesys.conf 2 >> /home/logs/glink2.log 2>&1 &
cd /home/glinkd && ./glinkd gamesys.conf 3 >> /home/logs/glink3.log 2>&1 &
sleep 1

echo "[9/9] Starting Game Server (gs)..."
cd /home/gamed && ./gs gs.conf > /home/logs/gs.log 2>&1 &
sleep 2

echo ""
echo "=========================================="
echo " All services started."
echo "=========================================="
echo ""
echo " Game Connection Ports:"
echo "   31001 - glinkd instance 1"
echo "   31002 - glinkd instance 2"  
echo "   31003 - glinkd instance 3"
echo "   29200 - gauthd (authentication)"
echo ""
echo " Logs: /home/logs/"
echo " Stop: bash /home/stop.sh"
echo ""

# Keep container alive - tail the main game server log
tail -f /home/logs/gs.log