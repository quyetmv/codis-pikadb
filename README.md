# Codis + PikaDB Lab

Lab này dùng `Codis` để shard traffic Redis protocol sang nhiều node `PikaDB`, phù hợp để học cách:

- dựng một cụm proxy + dashboard + coordinator,
- add nhiều backend Pika theo group,
- chia slot,
- test read/write qua proxy,
- diễn tập các tình huống vận hành cơ bản.

README này đã gộp luôn phần thao tác từ `PRACTICE.md` để mình chỉ cần nhìn một chỗ là đủ.

## 1. Topology của lab

`docker-compose.yml` hiện tại dựng các thành phần sau:

- `zookeeper`: coordinator cho Codis, port `2181`
- `codis-dashboard`: dashboard/API, port `18080`, admin `11080`
- `codis-fe`: web UI, port `9090`
- `codis-proxy-1..6`: 6 proxy stateless
- `pika-group1..4`: mỗi group có `master` + `slave`
- `pika-exporter`: exporter phục vụ quan sát metric

Port map đáng chú ý:

| Thành phần | Host port | Ghi chú |
| --- | --- | --- |
| Codis FE | `9090` | UI quản trị |
| Codis Dashboard | `18080` | API/topom |
| Codis Proxy 1 | `19000` | client traffic |
| Codis Proxy 2 | `19001` | client traffic |
| Codis Proxy 3 | `19002` | client traffic |
| Codis Proxy 4 | `19003` | client traffic |
| Codis Proxy 5 | `19004` | client traffic |
| Codis Proxy 6 | `19005` | client traffic |
| Proxy admin 1..6 | `11000`..`11005` | admin endpoint |
| Pika group 1 master/slave | `9221`, `9222` | backend |
| Pika group 2 master/slave | `9223`, `9224` | backend |
| Pika group 3 master/slave | `9225`, `9226` | backend |
| Pika group 4 master/slave | `9227`, `9228` | backend |
| Pika exporter | `9400` | metric exporter |

Auth hiện tại trong repo:

- `product_auth = YourStrongPass`
- `session_auth = YourStrongPass`
- các node Pika cũng đang `requirepass : YourStrongPass`

Nếu đổi password trong config thì nhớ đổi cả lệnh test tương ứng.

## 2. Khởi động lab

Từ thư mục này:

```bash
docker compose up -d
docker compose ps
```

Kiểm tra nhanh các service quan trọng:

```bash
docker logs codis-dashboard
docker logs codis-proxy-1
docker logs pika-group1-master
```

Sau khi lên xong có thể mở:

- Codis FE: `http://localhost:9090`
- Dashboard API: `http://localhost:18080/api/topom`

## 3. Bootstrap Codis với 4 group Pika

Vào container dashboard:

```bash
docker exec -it codis-dashboard /bin/bash
cd /codis/bin
```

### 3.1 Tạo 4 group

```bash
./codis-admin --dashboard=codis-dashboard:18080 --create-group --gid=1
./codis-admin --dashboard=codis-dashboard:18080 --create-group --gid=2
./codis-admin --dashboard=codis-dashboard:18080 --create-group --gid=3
./codis-admin --dashboard=codis-dashboard:18080 --create-group --gid=4
```

### 3.2 Add backend Pika vào từng group

```bash
./codis-admin --dashboard=codis-dashboard:18080 \
  --group-add --gid=1 --addr=pika-group1-master:9221
./codis-admin --dashboard=codis-dashboard:18080 \
  --group-add --gid=1 --addr=pika-group1-slave:9221

./codis-admin --dashboard=codis-dashboard:18080 \
  --group-add --gid=2 --addr=pika-group2-master:9221
./codis-admin --dashboard=codis-dashboard:18080 \
  --group-add --gid=2 --addr=pika-group2-slave:9221

./codis-admin --dashboard=codis-dashboard:18080 \
  --group-add --gid=3 --addr=pika-group3-master:9221
./codis-admin --dashboard=codis-dashboard:18080 \
  --group-add --gid=3 --addr=pika-group3-slave:9221

./codis-admin --dashboard=codis-dashboard:18080 \
  --group-add --gid=4 --addr=pika-group4-master:9221
./codis-admin --dashboard=codis-dashboard:18080 \
  --group-add --gid=4 --addr=pika-group4-slave:9221
```

### 3.3 Tạo và online 6 proxy

```bash
for i in `seq 1 6`; do
  ./codis-admin --dashboard=codis-dashboard:18080 \
    --create-proxy --addr=codis-proxy-$i:11000

  ./codis-admin --dashboard=codis-dashboard:18080 \
    --online-proxy --addr=codis-proxy-$i:11000
done
```

Nếu proxy đã tồn tại metadata mà chỉ bị restart, thường chỉ cần online lại:

```bash
for i in `seq 1 6`; do
  ./codis-admin --dashboard=codis-dashboard:18080 \
    --online-proxy --addr=codis-proxy-$i:11000
done
```

### 3.4 Chia slot cho 4 group

`dashboard.toml` đang để `slot_num = 1024`, nên có thể chia đều như sau:

- group 1: slot `0-255`
- group 2: slot `256-511`
- group 3: slot `512-767`
- group 4: slot `768-1023`

Ví dụ:

```bash
./codis-admin --dashboard=codis-dashboard:18080 \
  --slot-action --create-range 0 255 --gid=1

./codis-admin --dashboard=codis-dashboard:18080 \
  --slot-action --create-range 256 511 --gid=2

./codis-admin --dashboard=codis-dashboard:18080 \
  --slot-action --create-range 512 767 --gid=3

./codis-admin --dashboard=codis-dashboard:18080 \
  --slot-action --create-range 768 1023 --gid=4
```

Lưu ý: cú pháp `codis-admin` có thể lệch nhẹ theo version image. Nếu command báo sai option thì chạy `./codis-admin --help` và map lại theo cùng ý nghĩa: tạo range slot và gán về đúng `gid`.

## 4. Test qua Codis Proxy

Kết nối vào proxy 1 từ host:

```bash
redis-cli -h 127.0.0.1 -p 19000 -a YourStrongPass
```

Test nhanh:

```redis
PING
SET demo:key "hello"
GET demo:key
HSET svc:user:1 name "boss"
HGETALL svc:user:1
EXPIRE demo:key 60
TTL demo:key
MSET user:1 a user:2 b
MGET user:1 user:2
```

Có thể benchmark nhanh:

```bash
redis-benchmark -h 127.0.0.1 -p 19000 -a YourStrongPass -n 10000 -c 50 -t get,set
```

## 5. Chạy script load test đi kèm

Script [`test-write-read-load.sh`](/mnt/c/Users/quyetmv/workspace-pc/learning/labs/codis-pikadb/test-write-read-load.sh) tạo:

- 3 writer song song với prefix `user`, `product`, `order`
- 2 reader chạy định kỳ

Ví dụ bắn qua Codis Proxy:

```bash
chmod +x ./test-write-read-load.sh
./test-write-read-load.sh localhost 19000 2000 YourStrongPass
```

Trong đó:

- `localhost`: host truy cập
- `19000`: cổng proxy, không phải cổng backend Pika
- `2000`: số write ops/giây cho mỗi writer
- `YourStrongPass`: password hiện tại

## 6. Thao tác vận hành thường gặp

### Remove proxy cũ

Nếu proxy container đổi IP hoặc metadata bị lệch, remove theo `token` thường an toàn hơn remove theo `addr`.

Ví dụ:

```bash
./codis-admin --dashboard=codis-dashboard:18080 \
  --remove-proxy --token=<proxy-token> --force
```

Hoặc nếu địa chỉ vẫn đúng:

```bash
./codis-admin --dashboard=codis-dashboard:18080 \
  --remove-proxy --addr=codis-proxy-1:11000 --force
```

Nên lấy `token` hiện tại từ Codis FE trước khi xóa, thay vì hard-code token cũ.

### Kiểm tra proxy failover

```bash
docker stop codis-proxy-1
redis-cli -h 127.0.0.1 -p 19001 -a YourStrongPass PING
```

Mục tiêu:

- chứng minh proxy là stateless,
- client có thể chuyển sang proxy khác,
- dữ liệu không mất khi một proxy chết.

### Kiểm tra backend failure

Ví dụ:

```bash
docker stop pika-group1-master
```

Theo dõi:

- Codis phản ứng thế nào,
- slave có thể promote ra sao,
- slot của group đó bị ảnh hưởng gì,
- ứng dụng thấy timeout hay lỗi gì.

### Kiểm tra reshard / slot migration

Đây là bài test quan trọng nhất của Codis. Nên thử:

1. Chọn một dải slot đang nằm ở group 1 hoặc 2.
2. Move sang group khác.
3. Bắn benchmark hoặc chạy script load trong lúc migrate.
4. Quan sát latency spike, error rate và tính nhất quán dữ liệu.

### Kiểm tra command compatibility

Nên test riêng các nhóm lệnh dễ có caveat:

- `MULTI/EXEC`
- `EVAL/EVALSHA`
- `MGET/MSET`
- `SCAN`
- `PUBSUB`
- `BRPOP/BLPOP`
- stream commands nếu workload có dùng

## 7. Runbook tối thiểu nên có

Nếu muốn đi từ lab sang môi trường nghiêm túc hơn, tối thiểu nên có các playbook sau:

### Add new Redis/Pika group

1. Provision master + replica.
2. Health check backend.
3. Tạo group mới trên Codis.
4. Add backend nodes.
5. Migrate slot từng đợt nhỏ.
6. Theo dõi p99 latency và error rate.
7. Chốt rebalance.

### Remove group

1. Kiểm tra slot còn nằm trên group hay không.
2. Migrate toàn bộ slot ra group khác.
3. Xác nhận group rỗng.
4. Remove group khỏi Codis.
5. Shutdown backend.

### Proxy scale-out

1. Thêm proxy mới.
2. Kiểm tra proxy register thành công.
3. Online proxy.
4. Add vào load balancer.
5. Canary rồi mới mở full traffic.

### Backend failover

1. Detect node fail.
2. Kiểm tra replica health.
3. Promote replica theo SOP.
4. Cập nhật metadata nếu cần.
5. Verify lại read/write.
6. Postmortem.

### Service migration

1. Phân loại workload.
2. Chọn target pool/group.
3. Chọn chiến lược migrate dữ liệu.
4. Canary một service trước.
5. Monitor.
6. Rollout theo đợt.
7. Có rollback plan rõ ràng.

### Password rotation

1. Thêm auth mới trên backend/proxy.
2. Canary một phần traffic.
3. Rollout config app.
4. Gỡ auth cũ.
5. Verify reconnect và read/write.

## 8. Những gì còn thiếu để gọi là production-ready

`docker-compose.yml` này phù hợp cho lab hoặc POC. Nếu muốn production hóa thì nên bổ sung:

- persistent volume và chiến lược backup/restore,
- monitoring cho Pika, Codis proxy, dashboard,
- centralized logs,
- load balancer phía trước nhiều proxy,
- anti-affinity hoặc multi-AZ,
- quản lý secret/password bài bản,
- network policy và control plane security,
- SOP failover thật rõ ràng,
- kịch bản kiểm thử định kỳ cho reshard và disaster recovery.

## 9. Tham khảo khi thực hành

- Codis: `https://github.com/CodisLabs/codis`
- Pika: `https://github.com/OpenAtomFoundation/pika`
- Redis: `https://github.com/redis/redis`
- Predixy: `https://github.com/joyieldInc/predixy`
- RedisShake: `https://github.com/tair-opensource/RedisShake`
