// Copyright 2026 The ThunderID Authors
// SPDX-License-Identifier: Apache-2.0

import Foundation

extension JaJPStrings {
    /// The ja-JP strings of the active sessions components.
    static let sessions: [String: String] = [
        "user.sessions.heading": "アクティブなセッション",
        "user.sessions.summary": "{count} 件のアクティブなセッション · 心当たりのないものは無効化してください",
        "user.sessions.summary.only": "これが唯一のアクティブなセッションです",
        "user.sessions.current": "このデバイス",
        "user.sessions.ip": "IP アドレス",
        "user.sessions.signed_in": "ログイン日時",
        "user.sessions.unknown": "不明",
        "user.sessions.device": "{os} の {browser}",
        "user.sessions.unknown_device": "不明なデバイス",
        "user.sessions.last_active": "最終アクティブ",
        "user.sessions.applications": "アプリケーション",
        "user.sessions.applications.scroll_left": "アプリケーションを左にスクロール",
        "user.sessions.applications.scroll_right": "アプリケーションを右にスクロール",
        "user.sessions.revoke": "無効化",
        "user.sessions.revoke_session": "セッションを無効化",
        "user.sessions.revoke_others": "他のすべてを無効化",
        "user.sessions.revoke_others.confirm": "他のすべてのセッションを無効化しますか？このデバイスはログインしたままです。",
        "user.sessions.revoke.confirm": "{device} のセッションを無効化しますか？",
        "user.sessions.cancel": "キャンセル",
        "user.sessions.empty": "アクティブなセッションはありません。",
        "user.sessions.load.error": "セッションの読み込み中にエラーが発生しました。もう一度お試しください。",
        "user.sessions.revoke.error": "セッションの無効化中にエラーが発生しました。もう一度お試しください。"
    ]
}
