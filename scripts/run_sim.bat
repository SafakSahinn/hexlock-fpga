@echo off
rem Runs the self-checking testbench in both configurations with Vivado xsim.
rem Usage: scripts\run_sim.bat   (from the repository root; Vivado's bin folder on PATH or VIVADO_BIN set)
setlocal
if "%VIVADO_BIN%"=="" set VIVADO_BIN=C:\AMDDesignTools\2026.1\Vivado\bin
if not exist sim mkdir sim
pushd sim
call "%VIVADO_BIN%\xvlog.bat" -nolog ..\rtl\hexlock_ctrl.v ..\rtl\hexlock_regbank.v ..\rtl\hexlock_verify.v ..\rtl\hexlock_failcnt.v ..\rtl\hexlock_top.v ..\tb\tb_hexlock.v || goto :err
for %%H in (0 1) do (
  call "%VIVADO_BIN%\xelab.bat" -nolog -debug typical -generic_top "HARDENED=%%H" tb_hexlock -s tb_h%%H || goto :err
  call "%VIVADO_BIN%\xsim.bat" -nolog tb_h%%H -runall -log sim_h%%H.log || goto :err
)
popd
findstr /b "RESULT METRIC NOTE FAIL" sim\sim_h0.log sim\sim_h1.log
exit /b 0
:err
popd
echo Simulation failed.
exit /b 1
