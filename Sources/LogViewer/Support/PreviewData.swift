/// Sample logs for SwiftUI previews, covering every level, trace IDs and an app-launch divider.
nonisolated enum PreviewData {
    // swiftlint:disable line_length
    static let sampleLog = #"""
    [2026-10-20 09:45:54.120][👨‍💻DEBUG] {Networking} 🔑[91B120B0] Authenticator: using valid OAuthToken
    [2026-10-20 09:45:54.348][👨‍💻DEBUG] {Networking} ⏬[91B120B0] returned with status: 200
    [2026-11-06 11:04:30.001][ℹ️INFO] {AppLog} == launched app 1.0.0 - 3144
    [2026-11-06 11:04:30.015][ℹ️INFO] {Marketing Service} in-app message presenter installed
    [2026-11-06 11:04:30.230][⚠️WARNING] {LiveActivityService} Push token not available yet, retrying
    [2026-11-06 11:04:30.512][☠️ERROR] {HealthKitService} 🔴 HKObserverQuery returned error, Error Domain=com.apple.healthkit Code=5 "Authorization not determined"
    [2026-11-06 11:04:30.640][👨‍💻DEBUG] {Tracking} Track event: session_started - Parameters: ["is_first_launch": "false", "push_permission": "granted", "theme": "dark", "region": "eu"]
    [2026-11-12 09:07:30.077][ℹ️INFO] {Router} 🚌 Presenting sheet feedbackSurvey(id: 0f3c2a6e-1b7d-4c55-9e2a-7d4b8f1a2c33)
    """#
    // swiftlint:enable line_length
}
