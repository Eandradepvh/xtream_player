# Ajusta o tizen-manifest.xml gerado pelo flutter-tizen:
#  - api-version conforme o ano da TV (define a biblioteca do player AVPlay)
#  - perfil "tv"
#  - permissão de internet
param([string]$ApiVersion = "6.5")

$path = Join-Path (Get-Location) "tizen\tizen-manifest.xml"
[xml]$xml = Get-Content $path -Raw
$m = $xml.DocumentElement
$ns = $m.NamespaceURI

$m.SetAttribute("api-version", $ApiVersion)

$profile = $m.SelectSingleNode("*[local-name()='profile']")
if ($profile -ne $null) { $profile.SetAttribute("name", "tv") }

$priv = $m.SelectSingleNode("*[local-name()='privileges']")
if ($priv -eq $null) {
    $priv = $xml.CreateElement("privileges", $ns)
    [void]$m.AppendChild($priv)
}
$internet = "http://tizen.org/privilege/internet"
$has = $false
foreach ($p in $priv.ChildNodes) { if ($p.InnerText -eq $internet) { $has = $true } }
if (-not $has) {
    $e = $xml.CreateElement("privilege", $ns)
    $e.InnerText = $internet
    [void]$priv.AppendChild($e)
}

$xml.Save($path)
Write-Host "tizen-manifest.xml ajustado (api-version=$ApiVersion, perfil tv, internet)."
