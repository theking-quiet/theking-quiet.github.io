/* 阅读 · Capacitor 插件加载器（ES module）
 *
 * 无打包步骤的手写 JS：插件 ESM 直接以 importmap 引入。
 * - @capacitor/core：vendor/cap/capacitor-core.js（ESM 单文件）
 * - @capawesome/capacitor-file-picker 6.2.0：vendor/cap/file-picker/
 * - @capacitor/filesystem 6.0.4：vendor/cap/filesystem/
 * - @capacitor/app 6.0.3：vendor/cap/app/（只用 appUrlOpen / getLaunchUrl，
 *   接“用阅读打开”：别的 App 分享 EPUB/TXT 时系统把文件拷进 Documents/Inbox）
 * 加载失败（例如纯网页环境）不阻塞主程序：window.ReaderCap 为 null，
 * app.js 会回落到 <input type=file> 与 IndexedDB。
 * 真机 App 内：Capacitor 原生桥接管插件调用，走系统文件选择器与沙箱。
 */
window.ReaderCap = null;
// “用阅读打开”收到的文件 URL（冷启动时先到这里，app.js 初始化后取走；
// 保留已有的值，别用 null 覆盖——注入脚本可能在模块执行前就设好了）
window.__readerOpenUrl = window.__readerOpenUrl || null;
try {
  const [{ FilePicker }, { Filesystem, Directory }] = await Promise.all([
    import('./vendor/cap/file-picker/index.js'),
    import('./vendor/cap/filesystem/index.js'),
  ]);
  window.ReaderCap = { FilePicker, Filesystem, Directory };
  // 原生环境判定：Capacitor 注入的桥（iOS 真机）才算原生；网页里只是 web 实现。
  const cap = window.Capacitor;
  window.ReaderCap.isNative = !!(cap && typeof cap.isNativePlatform === 'function' && cap.isNativePlatform());
} catch (err) {
  console.warn('[阅读] Capacitor 插件加载失败，已回落到网页导入/存储：', err);
  window.ReaderCap = null;
}
// App 插件单独加载：失败不影响文件选择器与文件系统。
// “用阅读打开”：系统把文件拷进 Documents/Inbox 后经 appUrlOpen 送达。
// 原生侧 retainUntilConsumed，冷启动时晚注册也不会丢；收到后先存起来并
// 发一个事件，app.js 初始化后取走（初始化前到的也不会丢，因为有存根）。
try {
  const { App } = await import('./vendor/cap/app/index.js');
  if (window.ReaderCap && window.ReaderCap.isNative && App && App.addListener) {
    window.ReaderCap.App = App;
    App.addListener('appUrlOpen', function (data) {
      if (data && data.url) {
        window.__readerOpenUrl = data.url;
        window.dispatchEvent(new CustomEvent('reader-open-url', { detail: data.url }));
      }
    });
  }
} catch (err) {
  console.warn('[阅读] App 插件加载失败，“用阅读打开”不可用：', err);
}
window.__readerCapReady = true;
window.dispatchEvent(new Event('readercap-ready'));
