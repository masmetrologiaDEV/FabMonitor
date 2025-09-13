Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

# Crear formulario
$form = New-Object System.Windows.Forms.Form
$form.Text = "Monitor de sesiones RDP"
$form.Size = New-Object System.Drawing.Size(600, 480)
$form.StartPosition = "CenterScreen"

# Botón verde arriba
$button = New-Object System.Windows.Forms.Button
$button.Text = "Verificar sesiones"
$button.Size = New-Object System.Drawing.Size(560, 30)
$button.Location = New-Object System.Drawing.Point(10, 10)
$button.BackColor = 'LightGreen'

# Tabla
$listView = New-Object System.Windows.Forms.ListView
$listView.Size = New-Object System.Drawing.Size(560, 350)
$listView.Location = New-Object System.Drawing.Point(10, 50)
$listView.View = 'Details'
$listView.FullRowSelect = $true
$listView.GridLines = $true
$listView.Columns.Add("IP", 200) | Out-Null
$listView.Columns.Add("Estado", 340) | Out-Null

# Barra de estado
$statusBar = New-Object System.Windows.Forms.StatusBar
$statusBar.Text = "Listo"

$form.Controls.Add($button)
$form.Controls.Add($listView)
$form.Controls.Add($statusBar)

# Lista de IPs
$ips = @("192.168.6.17", "192.168.6.18", "192.168.6.19", "192.168.6.20")

# Agregar filas iniciales
function InicializarTabla {
    $listView.Items.Clear()
    foreach ($ip in $ips) {
        $item = New-Object System.Windows.Forms.ListViewItem($ip)
        $item.SubItems.Add("Revisando...")
        $listView.Items.Add($item) | Out-Null
    }
}

InicializarTabla

# Importar credenciales
$credPath = "$env:USERPROFILE\credenciales_remotas.xml"

# Función para actualizar estado
function Update-Estado {
    param ($index, $estado)
    $form.Invoke([Action]{ $listView.Items[$index].SubItems[1].Text = $estado })
}

# Acción del botón
$button.Add_Click({
    $button.Enabled = $false
    $statusBar.Text = "Verificando equipos..."
    InicializarTabla

    for ($i = 0; $i -lt $ips.Count; $i++) {
        $ip = $ips[$i]
        $index = $i
        Start-Job -ScriptBlock {
            param ($ip, $index, $credPath)
            Import-Module Microsoft.PowerShell.Utility
            $cred = Import-Clixml -Path $credPath
            $estado = ""

            if ((Test-NetConnection -ComputerName $ip -Port 3389).TcpTestSucceeded) {
                try {
                    $sessions = Invoke-Command -ComputerName $ip -ScriptBlock { quser } -Credential $cred -ErrorAction Stop
                    $active = $sessions | Where-Object { $_ -match "Active" }
                    if ($active) {
                        $estado = "No Disponible"
                    } else {
                        $estado = "Disponible"
                    }
                } catch {
                    $estado = "Error al consultar sesiones"
                }
            } else {
                $estado = "Sin respuesta en puerto 3389"
            }

            $temp = [System.IO.Path]::GetTempFileName()
            Set-Content $temp "$index|$estado"
            return $temp
        } -ArgumentList $ip, $index, $credPath | Out-Null
    }

    # Recolector de resultados
    $timer = New-Object System.Windows.Forms.Timer
    $timer.Interval = 1000
    $timer.Add_Tick({
        Get-Job | Where-Object { $_.State -eq "Completed" } | ForEach-Object {
            $resultPath = Receive-Job $_
            Remove-Job $_
            if (Test-Path $resultPath) {
                $data = Get-Content $resultPath -Raw
                Remove-Item $resultPath -Force
                $split = $data -split '\|', 2
                $index = [int]$split[0]
                $estado = $split[1]
                Update-Estado -index $index -estado $estado
            }
        }

        if ((Get-Job).Count -eq 0) {
            $timer.Stop()
            $button.Enabled = $true
            $statusBar.Text = "Verificación finalizada"
        }
    })
    $timer.Start()
})

# Mostrar UI
[void]$form.ShowDialog()
