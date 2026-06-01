# WordVault 生词仓

WordVault 是一个本地 Mac 生词查询与复习应用。它支持输入英文单词查询释义，自动保存到本机生词本，并在后续通过搜索、筛选和状态标记进行复习。

## 功能

- 英文单词查询
- 英文释义、词性、例句、同义词、音标和发音
- 免费翻译接口补充中文解释
- 查询成功后自动保存
- 重复查询同一单词时更新查询次数，不新增重复记录
- 生词本搜索和状态筛选
- 标记“未学 / 熟悉”
- 本机 JSON 持久化

## 数据位置

应用数据保存在：

```text
~/Library/Application Support/WordVault/vocabulary.json
```

## 构建

这台机器默认 SDK 可能指向较新的 macOS SDK。项目的打包脚本会使用可用的 macOS 15.4 SDK，并把模块缓存放在项目内。

```bash
scripts/package_app.sh
```

生成的应用位于：

```text
outputs/WordVault.app
```

## 验证

运行核心逻辑检查：

```bash
env SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX15.4.sdk CLANG_MODULE_CACHE_PATH=.build/module-cache swift run WordVaultChecks -Xswiftc -module-cache-path -Xswiftc .build/module-cache
```

## 接口

- 英文词典：[Free Dictionary API](https://dictionaryapi.dev/)
- 中文翻译：[MyMemory Translated](https://mymemory.translated.net/doc/spec.php)
