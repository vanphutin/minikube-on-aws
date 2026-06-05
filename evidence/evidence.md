1. Kiến trúc tổng quan

Hệ thống này chạy theo kiểu người dùng ở ngoài internet sẽ truy cập vào địa chỉ cổng 80 của con load balancer ALB, rồi con ALB này sẽ tự động điều hướng luồng traffic đó vào máy chủ EC2 thông qua cổng NodePort 30080. Còn ở bên trong máy EC2 thì mình có cài đặt một cái dịch vụ socat để forward tiếp traffic từ cổng 30080 vào đúng con Minikube đang chạy Docker để tới được ứng dụng Nginx trong Kubernetes. Ngoài ra thì lúc khởi tạo xong hệ thống cũng tự động tạo ra file cấu hình của Kubernetes rồi tải lên S3 để từ máy local mình tải về dùng luôn, rất là tiện lợi.

2. Terraform providers

Trong bài này thì mình dùng bốn provider chính là AWS để tạo ra mấy cái như VPC, subnet, security group, EC2, ALB, S3 các thứ. Rồi dùng TLS để tạo ra SSH key tự động, tiếp đến là Local để ghi cái file key pem đó ra ngoài máy cho mình kết nối SSH, và cuối cùng là Null để chạy script Powershell đợi lấy file kubeconfig từ S3 về sau khi máy chủ hoàn tất cài đặt.

3. Network bằng Terraform

Về phần mạng thì mình thiết lập một cái VPC có dải IP là 10.0.0.0/16, rồi chia làm ba subnet gồm có Public 1 nằm ở zone a để chạy con EC2, Public 2 ở zone b và hai subnet này được gộp lại làm đầu vào cho con ALB vì ALB nó bắt buộc phải nằm ở hai subnet khác zone nhau để đảm bảo tính sẵn sàng cao. Còn lại một subnet Private ở zone a thì tạm thời để không. Tất cả đường truyền Public đều có định tuyến qua Internet Gateway để ra ngoài internet. Đây là cái hình vẽ thực tế bản đồ mạng cho bạn coi nha.

![alt text](vpcresourcemap.png)

4. EC2 và key pair

Máy chủ chạy Minikube thì mình dùng con EC2 loại t3.medium vì nó có đủ CPU với RAM để chạy được Kubernetes mượt mà. Ổ cứng thì mình gắn ổ dung lượng 30GB loại gp3 cho tốc độ đọc ghi nhanh và hệ điều hành là Amazon Linux 2023. Còn key để kết nối SSH thì được code Terraform tự động tạo ra rồi lưu thành file minikube-key.pem luôn ở thư mục gốc với quyền 0600 để đảm bảo bảo mật an toàn.

5. Security groups

Security group thì mình thiết lập hai cái, một cái cho ALB chỉ cho phép cổng HTTP 80 từ mọi nơi truy cập vào, và một cái cho EC2 thì mở cổng 22 để SSH, mở cổng 8443 để quản trị Kubernetes từ máy local và mở cổng 30080 cho ứng dụng. Nhưng cái cổng 30080 này chỉ cho phép truy cập từ chính security group của ALB thôi nên cực kỳ an toàn, người ngoài không thể quét hay truy cập thẳng vào EC2 qua cổng đó được.

6. Application Load Balancer

Con ALB này là loại công khai ngoài internet, nằm trên cả hai subnet public để chạy listener HTTP ở cổng 80 rồi forward trực tiếp traffic vào Target Group có đăng ký máy chủ EC2. Về thông số check health thì nó sẽ chạy kiểm tra ở cổng 30080 và vào đường dẫn gốc để kiểm tra mỗi 30 giây, nếu lỗi liên tiếp hai lần là báo unhealthy luôn.

7. Bootstrap EC2 bằng cloud-init

Khi EC2 bật lên thì nó sẽ tự động chạy file user_data.sh để cập nhật hệ thống rồi cài đặt Docker, conntrack, socat, jq, AWS CLI và kubectl. Tiếp đó nó sẽ bật Docker rồi start Minikube lên bằng driver Docker và gắn IP Public cho apiserver, rồi ghi các file cấu hình k8s như configmap, deployment, service của ứng dụng vào một thư mục rồi chạy kubectl apply. Tiếp đến là khởi tạo cái systemd service cho socat để tự động forward hai cổng 30080 và 8443 từ bên ngoài vào trong Minikube rồi đẩy file kubeconfig lên S3.

8. Kubernetes app

Mình triển khai một cái deployment Nginx chạy 2 pod để làm load balancer cho ổn định, và gắn volume mount vào một cái ConfigMap chứa file index.html được thiết kế giao diện Hello World hiển thị rất đẹp mắt để thay thế trang chào mặc định của Nginx, rồi phơi ra ngoài bằng một cái service kiểu NodePort ở cổng 30080. Đây là hình ảnh giao diện lúc mình truy cập qua link của ALB nè.

![result](result.png)

9. Outputs

Sau khi Terraform apply xong thì nó sẽ trả về hai cái output là alb_dns_name để mình lấy link vào web và minikube_public_ip của con EC2 để mình có thể dùng để SSH hoặc làm việc. Đây là cái hình mình chụp lại output lúc chạy xong cho bạn xem nha.

![alt text](output.png)

10. Lệnh triển khai

Để chạy hệ thống thì đầu tiên cứ vào thư mục rồi gõ lệnh terraform init để tải các provider về, rồi đến lệnh terraform plan để check lại thông tin các tài nguyên sẽ tạo, và cuối cùng là gõ lệnh terraform apply -auto-approve để cho nó tự động chạy mọi thứ trong vài phút là xong. Nếu sau này muốn xóa hết tài nguyên đi thì gõ lệnh terraform destroy -auto-approve là nó tự dọn sạch trên AWS cho mình.

11. Lỗi đã gặp và cách xử lý

Lúc làm thì mình gặp phải hai lỗi, đầu tiên là lỗi quyền file private key pem trên Windows nó báo quyền quá rộng không cho SSH thì mình phải dùng lệnh icacls để reset quyền, xóa thừa kế quyền và chỉ cho phép user hiện tại của mình được quyền đọc thôi. Lỗi thứ hai là lỗi 502 Bad Gateway từ ALB vì target unhealthy, nguyên nhân là do race condition trong file user_data.sh lúc đó script cứ lấy IP Public thay vào file cấu hình để chạy kubectl apply luôn trong khi dịch vụ socat chưa khởi động xong làm cho lệnh apply bị connection refused và ứng dụng Nginx chưa từng được deploy thực sự. Để fix thì mình sửa lại script cho nó deploy Nginx trước bằng localhost của máy, sau đó mới bật socat và tách file kubeconfig ra một bản riêng thay IP Public rồi up lên S3 thì mọi thứ hoạt động ngon lành.

12. Lệnh kiểm tra sau khi triển khai

Muốn kiểm tra từ máy local thì bạn dùng lệnh kubectl check node hoặc check pod bằng file kubeconfig.yaml đã được tự động tải về máy, hoặc dùng curl gọi thử đến link của ALB. Còn nếu SSH trực tiếp vào EC2 bằng file pem thì bạn check trạng thái của Minikube bằng lệnh minikube status, hoặc xem log khởi tạo trong file log và check xem socat có chạy bình thường không bằng lệnh systemctl status socat-forwarder, hoặc dùng lệnh ss -tuln để xem các cổng mạng có đang thực sự mở hay không.
