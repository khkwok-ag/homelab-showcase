apiVersion: v1
kind: Pod
metadata:
  name: photo-browser
  namespace: default
spec:
  containers:
    - name: alpine
      image: alpine
      command: ["sh", "-c", "sleep 3600"]
      volumeMounts:
        - name: photos
          mountPath: /mnt/photos
  volumes:
    - name: photos
      nfs:
        server: 10.20.40.10
        path: /mnt/Pool3/photo-albums/operatorag      # 直指根目錄 / 舊有 data
