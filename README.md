## Troubleshooting: Connecting to Remote ClickHouse

When connecting to the remote ClickHouse instance (`applog.xomdata.com`) via Python (`clickhouse-connect`) or DBeaver, you may encounter the following connection issue.

---

### Issue: `HTTP 403 Forbidden` (Python) & `Internal error (NPE)` (DBeaver) on Port `80`

#### Symptoms
* **Python (`clickhouse-connect`)** fails when connecting over plain HTTP on port `80`:
  ```text
  clickhouse_connect.driver.exceptions.DatabaseError: HTTP driver received HTTP status 403, server response: Forbidden (for url http://applog.xomdata.com:80)
  ```
* **DBeaver** fails when configured with `Host: applog.xomdata.com` and `Port: 80`:
  ```text
  SQL Error [HY000]: Cannot invoke "java.net.Socket.setSoTimeout(int)" because "sock" is null
  Internal error (NPE)
  ```

#### Root Cause
The ClickHouse server sits behind a **Caddy reverse proxy** that enforces **HTTPS (TLS) on port `443`** and rejects unencrypted HTTP traffic on port `80` (as well as bare `HEAD` requests to `/`) with `403 Forbidden`. In DBeaver, receiving a `403`/rejected response on port `80` before a valid socket session is established triggers a `NullPointerException` in the JDBC driver.

#### Verification
You can confirm endpoint health and HTTPS routing using `curl`:
```bash
curl -i "https://applog.xomdata.com/ping"
# Expected output: HTTP/1.1 200 OK ... Ok.
```

#### Solution

##### 1. Python (`clickhouse-connect`)
Connect over HTTPS by setting `port=443` and `secure=True` (use environment variables to avoid hardcoding credentials):

```python
import os
from dotenv import load_dotenv
import clickhouse_connect

load_dotenv()

client = clickhouse_connect.get_client(
    host=os.getenv("CLICKHOUSE_HOST", "applog.xomdata.com"),
    port=443,
    secure=True,
    username=os.getenv("CLICKHOUSE_USER"),
    password=os.getenv("CLICKHOUSE_PASSWORD"),
)

if client.ping():
    print("Connection successful")
```

##### 2. DBeaver (JDBC)
1. Open **Connection Settings** -> **Main** tab:
   * **Host:** `applog.xomdata.com`
   * **Port:** `443`
   * **Database/Schema:** `default` *(or your target database)*
   * **Username / Password:** Your ClickHouse credentials
2. Enable SSL:
   * Click **+ SSH, SSL, ...** (top right) -> **SSL** -> check **Use SSL** (or set `ssl = true` under **Driver properties**).
   * *(Optional)* If using **Connect by URL**, set the JDBC URL to:
     ```text
     jdbc:clickhouse:https://applog.xomdata.com:443
     ```
3. Click **Test Connection ...** to verify connectivity.