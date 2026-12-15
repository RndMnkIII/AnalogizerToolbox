@echo off
REM Empaqueta el core tras compilar en Quartus: invierte los bits del .rbf y arma
REM release\ (Cores, Platforms, Assets) + el ZIP para descomprimir en la SD.
REM Uso: pack.bat [ruta\al\fichero.rbf]  (por defecto src\fpga\output_files\ap_core.rbf)
setlocal
set "ROOT=%~dp0"
set "CORE=RndMnkIII.AnalogizerToolbox"
set "RBF=%~1"
if "%RBF%"=="" set "RBF=%ROOT%src\fpga\output_files\ap_core.rbf"
if not exist "%RBF%" ( echo ERROR: no encuentro "%RBF%" - compila antes en Quartus & exit /b 1 )
set "OUT=%ROOT%release"
if exist "%OUT%" rmdir /s /q "%OUT%"
mkdir "%OUT%\Assets\analogizer\common"
mkdir "%OUT%\Assets\jtpatreon\common"
REM una carpeta vacia no sobrevive en algunos descompresores (movil, sobre todo): cada una lleva un texto pequeno
echo Analogizer Toolbox saves analogizer.bin in this folder. Keep it.> "%OUT%\Assets\analogizer\common\AnalogizerToolbox.txt"
echo Analogizer Toolbox saves crtcfg.bin in this folder, which the jtcores read. Keep it.> "%OUT%\Assets\jtpatreon\common\AnalogizerToolbox.txt"
xcopy /e /i /q /y "%ROOT%dist\Cores" "%OUT%\Cores" >nul
xcopy /e /i /q /y "%ROOT%dist\Platforms" "%OUT%\Platforms" >nul
powershell -NoProfile -Command "$l=[byte[]](0..255|ForEach-Object{$r=0;for($j=0;$j -lt 8;$j++){if($_ -band (1 -shl $j)){$r=$r -bor (128 -shr $j)}};$r}); $b=[IO.File]::ReadAllBytes('%RBF%'); for($i=0;$i -lt $b.Length;$i++){$b[$i]=$l[$b[$i]]}; [IO.File]::WriteAllBytes('%OUT%\Cores\%CORE%\bitstream.rbf_r',$b)"
if errorlevel 1 ( echo ERROR al invertir los bits & exit /b 1 )
if exist "%ROOT%%CORE%.zip" del "%ROOT%%CORE%.zip"
powershell -NoProfile -Command "Compress-Archive -Path '%OUT%\*' -DestinationPath '%ROOT%%CORE%.zip'"
echo OK: %OUT%  y  %ROOT%%CORE%.zip  (descomprimir en la raiz de la SD)
