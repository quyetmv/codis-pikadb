docker exec -it codis-dashboard /bin/bash
cd /codis/bin

# Tạo 4 group
./codis-admin --dashboard=codis-dashboard:18080 \
  --create-group --gid=1

./codis-admin --dashboard=codis-dashboard:18080 \
  --create-group --gid=2

./codis-admin --dashboard=codis-dashboard:18080 \
  --create-group --gid=3

./codis-admin --dashboard=codis-dashboard:18080 \
  --create-group --gid=4

# Thêm Pika master/slave vào group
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

# # 2) tạo/online proxy (tùy state hiện tại)

for i in `seq 1 6`; do
./codis-admin --dashboard=codis-dashboard:18080 \
  --create-proxy --addr=codis-proxy-$i:11000 \
&& \
./codis-admin --dashboard=codis-dashboard:18080 \
  --online-proxy --addr=codis-proxy-$i:11000; \
done


## online lại proxy sau khi restart

for i in `seq 1 6`; do
./codis-admin --dashboard=codis-dashboard:18080 \
  --online-proxy --addr=codis-proxy-$i:11000; \
done


# xoá theo token (an toàn nhất trong trường hợp container đã đổi IP/addr)
./codis-admin --dashboard=codis-dashboard:18080 \
  --remove-proxy --token=279ecbd457faf5da50fa945123b67412 --force

# hoặc nếu addr vẫn đúng:
./codis-admin --dashboard=codis-dashboard:18080 \
  --remove-proxy --addr=codis-proxy-1:11000 --force


./codis-admin --dashboard=codis-dashboard:18080 \
  --remove-proxy --token=56040e51769e3308d2c3c9cfb2543fa5 --force
