================================================================
  TeaFlow OS (26_OS) 答辩演示速查
================================================================

1. 一键启动（Ubuntu 22.04 / 24.04 通用，U 盘或本地目录均可）：

   方式 A（插上 U 盘后终端输入）：
     cd /media/$USER/26_OS_DEMO/26_OS_Demo
     bash start_demo.sh

   方式 B（任意目录 / 克隆仓库根目录 / 虚拟机桌面）：
     在文件夹内右键“在终端中打开”，直接输入：
     bash start_demo.sh

2. 启动后会自动完成：
   - 启动本地上位机服务（默认 http://127.0.0.1:8765，如被占用自动顺延）
   - 自动在浏览器打开上位机可视化界面
   - 在当前终端同步播放：完整调度实时过程 -> 策略对比 -> 死锁三策略对比
   - 随后停留在交互控制台，保持上位机持续运行，按 1-9 可随时演示对应功能，按 q 或 Ctrl+C 一键停止退出

3. 如需单独跑某项命令（在 26_OS 仓库根目录执行）：

   python3 run_demo.py --scenario baseline --live --delay 0.2
   python3 run_demo.py --scenario compare
   python3 run_demo.py --scenario deadlock --view trace
   python3 scripts/check_policies.py --no-archive
   python3 -m unittest discover -s tests -v
   python3 dashboard_server.py

4. 常见问题：
   - 浏览器没自动弹出：直接复制终端里显示的 http://127.0.0.1:8765 到浏览器打开即可。
   - 端口被占用：脚本会自动切换到 8766 等空闲端口，也可手动指定：
       bash start_demo.sh --port 8766
   - 虚拟机或投影掉帧：在上位机页面右上角“控制台设置”中关闭动效开关即可。
   - 完整无交互自检：
       bash start_demo.sh --check
================================================================
