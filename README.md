6. Playbook khởi động lab Codis

Bước 1: dựng lab

docker compose up -d
docker compose ps

Bước 2: kiểm tra container

docker logs codis-dashboard
docker logs codis-proxy-1
docker logs codis-proxy-2

Bước 3: đăng ký backend Redis vào Codis

Tùy image Codis có kèm codis-admin hay không. Nếu có:

docker exec -it codis-dashboard \
codis-admin --dashboard=127.0.0.1:18080 --create-proxy -x 127.0.0.1:19000

Thực tế thường proxy tự đăng ký qua coordinator, nên bước này có thể không cần.

Tiếp theo add group:

docker exec -it codis-dashboard \
codis-admin --dashboard=127.0.0.1:18080 --create-group --gid=1

docker exec -it codis-dashboard \
codis-admin --dashboard=127.0.0.1:18080 --group-add --gid=1 --addr=redis-g1-master:6379

docker exec -it codis-dashboard \
codis-admin --dashboard=127.0.0.1:18080 --group-add --gid=1 --addr=redis-g1-replica:6379 --datacenter=dc1

Group 2:

docker exec -it codis-dashboard \
codis-admin --dashboard=127.0.0.1:18080 --create-group --gid=2

docker exec -it codis-dashboard \
codis-admin --dashboard=127.0.0.1:18080 --group-add --gid=2 --addr=redis-g2-master:6379

docker exec -it codis-dashboard \
codis-admin --dashboard=127.0.0.1:18080 --group-add --gid=2 --addr=redis-g2-replica:6379 --datacenter=dc1

Bước 4: phân slot

Ví dụ chia đều slot:

• group 1: một nửa slot đầu
• group 2: một nửa slot sau

Cú pháp codis-admin có thể khác theo version, nhưng đại ý:

docker exec -it codis-dashboard \
codis-admin --das
[3/17/2026 9:56 AM] Jarvis: hboard=127.0.0.1:18080 --slot-action --create-range 0 511 --gid=1

docker exec -it codis-dashboard \
codis-admin --dashboard=127.0.0.1:18080 --slot-action --create-range 512 1023 --gid=2

Lưu ý: số slot mặc định/cú pháp có thể khác theo release Codis image mà team dùng. Nếu version lệch, chỉ cần chỉnh command theo codis-admin --help.
[3/17/2026 9:56 AM] Jarvis: Bước 5: test qua proxy

docker exec -it redis-cli redis-cli -h codis-proxy-1 -p 19000

Trong shell Redis:

SET demo:key "hello"
GET demo:key
HSET svcA:user:1 name "boss"
HGETALL svcA:user:1

───

7. Playbook test những thứ quan trọng nhất

7.1 Test cơ bản

• SET/GET
• EXPIRE/TTL
• HSET/HGETALL
• MGET/MSET
• pipeline

Ví dụ benchmark nhanh:

docker exec -it redis-cli redis-benchmark -h codis-proxy-1 -p 19000 -n 10000 -c 50 -t get,set

───

7.2 Test failover proxy

• stop codis-proxy-1
• app/test client chuyển sang codis-proxy-2 qua LB hoặc manual

docker stop codis-proxy-1
docker exec -it redis-cli redis-cli -h codis-proxy-2 -p 19000 PING

Mục tiêu:

• endpoint HA hoạt động
• proxy restart không làm mất dữ liệu vì proxy stateless

───

7.3 Test backend failure

Ví dụ kill redis-g1-master:

docker stop redis-g1-master

Theo dõi:

• Codis phản ứng ra sao
• thao tác promote replica/manual failover thế nào
• slot group đó có ảnh hưởng gì

Đây là chỗ team cần viết runbook rõ, vì production không nên “tới đâu hay tới đó”.

───

7.4 Test reshard / slot migration

Thêm group mới rồi migrate một phần slot sang group đó.

Ví dụ thêm:

• redis-g3-master
• redis-g3-replica

Sau đó:

1. create group 3
2. add backend
3. move một dải slot từ group 1/2 sang group 3
4. bắn benchmark trong lúc migrate
5. đo latency spike và error rate

Đây là bài test “ăn tiền” nhất của Codis.

───

7.5 Test command compatibility

Team nên test riêng:

• MULTI/EXEC
• EVAL/EVALSHA
• MGET/MSET trên key cùng namespace
• SCAN
• PUBSUB
• BRPOP/BLPOP
• nếu có: stream commands

Vì đây là các nhóm dễ lòi caveat.

───

8. Runbook production-style tối thiểu cho Codis

Nếu team đi tiếp, tối thiểu phải có 6 playbook này:

Playbook A — Add new Redis group

1. provision Redis master + replica
2. health check
3. create group trên Codis
4. add backend nodes
5. migrate slot từng đợt
6. theo dõi p99/error
7. chốt rebalance

Playbook B — Remove Redis group

1. kiểm tra slot còn lại
2. migrate toàn bộ slot ra group khác
3. xác nhận group rỗng
4. remove group
5. shutdown backend

Playbook C — Proxy scale-out

1. thêm codis-proxy mới
2. xác nhận register OK
3. add vào LB
4. canary traffic
5. full traffic

Playbook D — Backend failover

1. detect node fail
2. confirm replica health
3. promote replica theo SOP
4. update Codis metadata/group role nếu cần
5. verify read/write
6. postmortem

Playbook E — Service migration

1. classify workload
2. choose target pool
3. data migration strategy: cold vs sync
4. canary 1 service
5. monitor
6. batch rollout
7. rollback plan

Playbook F — Password rotation

1. thêm auth mới backend/proxy
2. canary proxy
3. rollout app config
4. remove auth cũ
5. verify reconnect success

───

9. Những gì cần bổ sung trước khi gọi là “production-ready”

Compose trên chỉ để test/POC thôi nhé Boss. Lên production cần thêm:

• persistent volume cho metadata/backend phù hợp
• monitoring:
• Redis exporter
• proxy metrics
• dashboard health
• centralized logs
• backup/restore
• LB trước nhiều codis-proxy
• anti-affinity / multi-AZ
• security:
• password/ACL
• network policy
• secret management
• clear failover SOP

───

10. Các repo/link nên mở song song khi test

• Codis: https://github.com/CodisLabs/codis
• Predixy: https://github.com/joyieldInc/predixy
• Redis: https://github.com/redis/redis
• Dragonfly: https://github.com/dragonflydb/dragonfly
• RedisShake: https://github.com/tair-opensource (https://github.com/tair-opensource/RedisShake)