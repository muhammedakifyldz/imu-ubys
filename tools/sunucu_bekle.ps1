# ÜBYS sunucusunun cevap vermesini bekler (en çok N saniye).
# Çıkış kodu: 0 = hazır, 1 = cevap yok.
param([int]$Saniye = 90, [int]$Port = 8642)
$bitis = (Get-Date).AddSeconds($Saniye)
while ((Get-Date) -lt $bitis) {
  try {
    $r = Invoke-WebRequest -UseBasicParsing -TimeoutSec 2 "http://127.0.0.1:$Port/api/durum"
    if ($r.StatusCode -eq 200) { exit 0 }
  } catch { }
  Start-Sleep -Milliseconds 700
}
exit 1
