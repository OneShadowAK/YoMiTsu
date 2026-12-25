# Security Policy

## Supported Versions
| Version | Supported |
| :--- | :--- |
| `3.0.x` | Yes |
| `2.0.x` | Security fixes only |
| `< 2.0.0` | No — please upgrade to `v3.0.0` or later |

## Reporting a Vulnerability
If you discover a security vulnerability in **YoMiTsu (ヨミツ)** (such as an archive path-traversal bug, WebView/ad-blocker bypass, vault encryption flaw, or update verification issue), please **do not** open a public issue.

1. Email **`yomitsu.app@gmail.com`** with the subject `[Security] <short summary>`, **or** use **GitHub Private Vulnerability Reporting** under the **Security** tab of `YoMiTsuApp/YoMiTsu`.
2. Include the app version, OS/platform, steps to reproduce, and expected vs. actual behavior.
3. We aim to acknowledge reports within 72 hours and ship fixes in the next patch release.

## DMCA, Copyright & Source Takedown Inquiries
YoMiTsu is a client-side reader, player, and tracker application; it does not host third-party copyrighted media.

For DMCA notices, copyright concerns, or requests to disable/remove a specific source entry from [`YoMiTsuApp/yomitsu-parsers`](https://github.com/YoMiTsuApp/yomitsu-parsers), please contact:
- **Email:** `yomitsu.app@gmail.com`

## Security Design Notes
- No central backend server or mandatory account is operated by YoMiTsu.
- Android release APKs are signed with a single permanent release keystore stored exclusively in GitHub Actions Secrets.
- Update archive extraction strictly guards against zip-slip path traversal entries.
- Sensitive tokens (Creator PAT, Device Sync Key, Discussion Identity Key) stay strictly in local device storage and are never committed or logged.
- Native Rust builds encrypt backups using `ChaCha20-Poly1305` and validate TLS certificates by default.
