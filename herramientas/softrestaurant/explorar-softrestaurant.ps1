# =====================================================================
#  Explorar la base de SoftRestaurant (SOLO LECTURA)
#  Planilla de meseros - D'charly's
#
#  Qué hace: se conecta a la base de SoftRestaurant, revisa qué tablas
#  y columnas tiene para cuentas, pagos y propinas, y guarda un reporte
#  de texto en el Escritorio. NO modifica nada: solo hace consultas SELECT.
#
#  Cómo usarlo:
#   1. Copie este archivo a la computadora donde está SoftRestaurant.
#   2. Clic derecho sobre el archivo > "Ejecutar con PowerShell".
#   3. Si pregunta usuario de SQL, escriba el que use SoftRestaurant
#      (o deje vacío para entrar con el usuario de Windows).
#   4. Al terminar, abra "softrestaurant-reporte.txt" del Escritorio,
#      revíselo y envíelo.
# =====================================================================

$Servidor = "192.168.1.6\NATIONALSOFT"
$Base     = "softrestaurant11"

$ErrorActionPreference = "Stop"
$salida = Join-Path ([Environment]::GetFolderPath("Desktop")) "softrestaurant-reporte.txt"

Write-Host ""
Write-Host "Explorar base de SoftRestaurant ($Servidor / $Base)" -ForegroundColor Cyan
$usuario = Read-Host "Usuario de SQL (Enter = usar el usuario de Windows)"
if ($usuario) {
  $clave = Read-Host "Contraseña de SQL" -AsSecureString
  $plano = [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($clave))
  $cadena = "Server=$Servidor;Database=$Base;User ID=$usuario;Password=$plano;ApplicationIntent=ReadOnly;Connect Timeout=15"
} else {
  $cadena = "Server=$Servidor;Database=$Base;Integrated Security=True;ApplicationIntent=ReadOnly;Connect Timeout=15"
}

$con = New-Object System.Data.SqlClient.SqlConnection $cadena
try { $con.Open() } catch {
  Write-Host "No se pudo conectar: $($_.Exception.Message)" -ForegroundColor Red
  Read-Host "Presione Enter para cerrar"; exit 1
}

function Consulta([string]$sql) {
  $cmd = $con.CreateCommand(); $cmd.CommandText = $sql; $cmd.CommandTimeout = 60
  $t = New-Object System.Data.DataTable
  (New-Object System.Data.SqlClient.SqlDataAdapter $cmd).Fill($t) | Out-Null
  return ,$t
}

$rep = New-Object System.Text.StringBuilder
function Titulo($txt) { [void]$rep.AppendLine(""); [void]$rep.AppendLine("==== $txt ====") }
function Tabla($t)    { [void]$rep.AppendLine(($t | Format-Table -AutoSize | Out-String -Width 400)) }

[void]$rep.AppendLine("Reporte SoftRestaurant - $(Get-Date -Format 'yyyy-MM-dd HH:mm')")
[void]$rep.AppendLine("Servidor: $Servidor  Base: $Base")

Titulo "Version de SQL Server"
Tabla (Consulta "SELECT @@VERSION AS version")

Titulo "Tablas relacionadas (nombre y cantidad de filas)"
Tabla (Consulta @"
SELECT t.name AS tabla, SUM(p.rows) AS filas
FROM sys.tables t JOIN sys.partitions p ON p.object_id = t.object_id AND p.index_id IN (0,1)
WHERE t.name LIKE '%cheque%' OR t.name LIKE '%pago%' OR t.name LIKE '%propina%'
   OR t.name LIKE '%mesero%' OR t.name LIKE '%turno%' OR t.name LIKE '%venta%'
GROUP BY t.name ORDER BY t.name
"@)

foreach ($tabla in @("cheques", "chequespagos", "meseros", "turnos")) {
  $existe = Consulta "SELECT COUNT(*) AS n FROM sys.tables WHERE name = '$tabla'"
  if ($existe.Rows[0].n -eq 0) { Titulo "Tabla $tabla : no existe"; continue }
  Titulo "Columnas de $tabla"
  Tabla (Consulta "SELECT COLUMN_NAME AS columna, DATA_TYPE AS tipo FROM INFORMATION_SCHEMA.COLUMNS WHERE TABLE_NAME = '$tabla' ORDER BY ORDINAL_POSITION")
}

# Muestra de cuentas recientes, solo columnas de fecha, folio e importes
$cols = Consulta @"
SELECT COLUMN_NAME FROM INFORMATION_SCHEMA.COLUMNS
WHERE TABLE_NAME = 'cheques'
  AND (COLUMN_NAME LIKE '%folio%' OR COLUMN_NAME LIKE '%fecha%' OR COLUMN_NAME LIKE '%cierre%'
    OR COLUMN_NAME LIKE '%propina%' OR COLUMN_NAME LIKE '%total%' OR COLUMN_NAME LIKE '%importe%'
    OR COLUMN_NAME LIKE '%cancel%' OR COLUMN_NAME LIKE '%pagado%' OR COLUMN_NAME LIKE '%mesero%')
"@
if ($cols.Rows.Count -gt 0) {
  $lista = ($cols.Rows | ForEach-Object { "[" + $_.COLUMN_NAME + "]" }) -join ", "
  Titulo "Muestra: 15 cuentas mas recientes de cheques (solo fechas, folios e importes)"
  Tabla (Consulta "SELECT TOP 15 $lista FROM cheques ORDER BY 1 DESC")
}

$existePagos = Consulta "SELECT COUNT(*) AS n FROM sys.tables WHERE name = 'chequespagos'"
if ($existePagos.Rows[0].n -gt 0) {
  # Solo folio, forma de pago, importes y propina (nada de referencias de tarjeta)
  $colsP = Consulta @"
SELECT COLUMN_NAME FROM INFORMATION_SCHEMA.COLUMNS
WHERE TABLE_NAME = 'chequespagos'
  AND (COLUMN_NAME LIKE '%folio%' OR COLUMN_NAME LIKE '%forma%' OR COLUMN_NAME LIKE '%importe%'
    OR COLUMN_NAME LIKE '%propina%' OR COLUMN_NAME LIKE '%fecha%')
"@
  if ($colsP.Rows.Count -gt 0) {
    $listaP = ($colsP.Rows | ForEach-Object { "[" + $_.COLUMN_NAME + "]" }) -join ", "
    Titulo "Muestra: 15 pagos mas recientes (chequespagos, solo folio, forma de pago e importes)"
    Tabla (Consulta "SELECT TOP 15 $listaP FROM chequespagos ORDER BY 1 DESC")
  }
}

$con.Close()
[IO.File]::WriteAllText($salida, $rep.ToString(), (New-Object System.Text.UTF8Encoding $true))
Write-Host ""
Write-Host "Listo. Reporte guardado en: $salida" -ForegroundColor Green
Write-Host "Revíselo y envíelo." -ForegroundColor Green
Read-Host "Presione Enter para cerrar"
