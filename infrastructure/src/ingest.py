import clickhouse_connect

# client = clickhouse_connect.get_client(host='localhost', username='default', password='')
client = clickhouse_connect.get_client(
    host='applog.xomdata.com',
    port=443,
    username='xomdata',
    password='Vyljk8uhGfkR25vuocmNaJ1wJjtJ6920EANi0JkU',
    # database='default'
)

if client.ping():
    print("Connection successful")
