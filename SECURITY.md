# Security Policy

## Supported Versions
| Version | Supported |
| :--- | :--- |
| `2.0.x` | Yes |
| `1.6.x` | Security fixes only |
| `< 1.6.0` | No — please upgrade to `v2.0.0` or later |

## Reporting a Vulnerability
If you discover a security vulnerability in **YoMiTsu (ヨミツ)** (such as an archive path-traversal bug, WebView/ad-blocker bypass, or update verification issue), please **do not** open a public issue.

1. Use **GitHub Private Vulnerability Reporting** under the **Security** tab of `OneShadowAK/YoMiTsu`.
2. Include the app version, OS/platform, steps to reproduce, and expected vs. actual behavior.
3. We aim to acknowledge reports within 72 hours and publish fixes in the next patch release.

## Security Design Notes
- No external backend server or telemetry is operated by YoMiTsu.
- Android release APKs are signed with a single permanent release keystore stored exclusively in GitHub Actions Secrets.
- Update archive extraction strictly guards against zip-slip path traversal entries.
- Local verification cookies (`cf_clearance`) stay strictly on the user's device.
