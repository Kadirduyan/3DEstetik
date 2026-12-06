# Ek kök sertifikalar (isteğe bağlı)

Kurumsal proxy veya antivirüs HTTPS taraması (ör. Avast / Kaspersky / Zscaler) olan ağlarda `pip` ve `git`
derleme sırasında `CERTIFICATE_VERIFY_FAILED` hatası verir. O ağın kök sertifikasını PEM biçiminde bu klasöre
`*.crt` uzantısıyla koyun; Dockerfile onu imajın güven deposuna ekler.

Windows'ta dışa aktarma (PowerShell, "Avast" yerine kendi sertifikanızın adı):
```powershell
$c = Get-ChildItem Cert:\LocalMachine\Root | Where-Object Subject -like "*Avast*" | Select-Object -First 1
"-----BEGIN CERTIFICATE-----`n$([Convert]::ToBase64String($c.RawData,'InsertLineBreaks'))`n-----END CERTIFICATE-----" | Out-File -Encoding ascii docker\certs\local-root.crt
```
Sertifika yalnız derleme adımlarında bind-mount edilir ve çalışma anında `/certs`'e bağlanır: **imaj katmanlarına
yazılmaz**, `.gitignore` ile repoya da girmez.
