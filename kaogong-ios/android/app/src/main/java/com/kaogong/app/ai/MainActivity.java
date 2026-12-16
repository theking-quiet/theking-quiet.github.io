package com.kaogong.app.ai;

/**
 * 2026-12-16 安卓原生化后，启动入口改为 NativeActivity（Kotlin/Compose，
 * 对齐 iOS 原生第一版）。本类保留为空壳，避免删除文件带来的构建引用问题；
 * Capacitor 依赖暂时保留（cap sync 流程不变），网页版保留为完整版，
 * 后续阶段再彻底移除 Capacitor 瘦身。
 */
public final class MainActivity {
    private MainActivity() {}
}
