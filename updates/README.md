# Android 稳定版更新

更新渠道从 0.6.0（versionCode 6）开始。仅对使用同一发布证书、同一包名 dev.readflow.readflow.stable、完全匹配基准文件的通用 APK 生效。证书 SHA-256 为 EF67411905944A12C23302EE9D5038357E3B316AA8495D4E11BD74F59073307B。

1. 递增 pubspec.yaml 版本号和构建号。通过 Android CI 取得候选 APK。发布证书私钥和密码均在仓库外，勿提交。用 Android SDK 的 apksigner 在受信任的本地环境签名，保存最终安装包作为下一次更新的基准。先核对签名和版本号，勿直接发布临时签名的候选包。
2. 用两份最终签名 APK 生成更新。下面示例由 6 升级到 7。脚本校验字节级还原。安装包文件名可自行调整。
3. 在装有旧包的测试设备上验证更新，确认应用数据仍在。将生成的三个更新文件放入同一次提交。保留旧版本的所有增量文件。不要提交安装包、私钥、密码或用户数据。

```sh
apksigner sign --ks "$KEYSTORE" --ks-key-alias readflow --ks-pass "file:$PASS_FILE" --out new.apk app-release.apk
apksigner verify --verbose --print-certs new.apk
python3 tests/update_test.py
python3 tools/make_update.py 6 7 old.apk new.apk
git add updates/6.json updates/6-7.bin updates/7.json
```

更新器仅在用户主动检查时读取对应构建号的 JSON。差异文件用大端 32 位整数表示记录数，随后是若干对偏移、长度。偏移为 -1 时后跟新数据，否则从已安装包复制字节。客户端限制记录数、下载量和输出大小，并核对旧包与新包 SHA-256、包名、版本及签名后调用系统安装器。更换 Flutter 引擎或字体可能增加下载体积。
