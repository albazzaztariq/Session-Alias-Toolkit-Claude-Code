@ECHO off
SETLOCAL EnableDelayedExpansion

REM ── Claude wrapper for cmd.exe ──────────────────────────────────────────
REM Resolves session aliases and launches picker for bare --resume.
REM Reads configuration from toolkit.env in the same directory.

SET "SCRIPT_DIR=%~dp0"
SET "ALIAS_FILE=%USERPROFILE%\.claude-aliases.json"
SET "ENV_FILE=%SCRIPT_DIR%toolkit.env"

REM ── Read toolkit.env ────────────────────────────────────────────────────
SET "INSTALL_TYPE="
SET "CLAUDE_EXE="
SET "CLI_JS="
SET "NODE_EXE="

IF EXIST "%ENV_FILE%" (
    FOR /F "usebackq eol=# tokens=1,* delims==" %%A IN ("%ENV_FILE%") DO (
        SET "%%A=%%B"
    )
)

REM ── Resolve Claude CLI command ──────────────────────────────────────────
SET "USE_NATIVE=0"
SET "RESOLVED_CLI="
SET "RESOLVED_NODE="

IF "%INSTALL_TYPE%"=="native" (
    IF DEFINED CLAUDE_EXE (
        IF EXIST "%CLAUDE_EXE%" (
            SET "USE_NATIVE=1"
            SET "RESOLVED_CLI=%CLAUDE_EXE%"
        )
    )
)

IF !USE_NATIVE!==0 (
    IF DEFINED CLI_JS (
        IF EXIST "!CLI_JS!" (
            SET "RESOLVED_CLI=!CLI_JS!"
            IF DEFINED NODE_EXE (
                SET "RESOLVED_NODE=!NODE_EXE!"
            ) ELSE (
                SET "RESOLVED_NODE=node.exe"
            )
        )
    )
)

REM Auto-detect npm if env didn't resolve
IF NOT DEFINED RESOLVED_CLI (
    SET "NPM_CLI=%APPDATA%\npm\node_modules\@anthropic-ai\claude-code\cli.js"
    IF EXIST "!NPM_CLI!" (
        SET "RESOLVED_CLI=!NPM_CLI!"
        IF EXIST "%APPDATA%\npm\node.exe" (
            SET "RESOLVED_NODE=%APPDATA%\npm\node.exe"
        ) ELSE (
            SET "RESOLVED_NODE=node.exe"
        )
    )
)

REM Auto-detect native binary on PATH (skip our own directory)
IF NOT DEFINED RESOLVED_CLI (
    FOR /F "delims=" %%P IN ('where claude.exe 2^>nul') DO (
        SET "CANDIDATE=%%~dpP"
        IF /I NOT "!CANDIDATE!"=="%SCRIPT_DIR%" (
            IF NOT DEFINED RESOLVED_CLI (
                SET "USE_NATIVE=1"
                SET "RESOLVED_CLI=%%P"
            )
        )
    )
)

IF NOT DEFINED RESOLVED_CLI (
    ECHO Error: Claude Code CLI not found.
    ECHO Run install.ps1 or create toolkit.env in %SCRIPT_DIR%
    EXIT /B 1
)

REM ── Detect bare --resume ────────────────────────────────────────────────
SET HAS_RESUME=0
SET RESUME_HAS_VALUE=0
SET NEXT_IS_RESUME=0

FOR %%A IN (%*) DO (
    IF !NEXT_IS_RESUME!==1 (
        SET NEXT_IS_RESUME=0
        SET "CHECK=%%A"
        IF "!CHECK:~0,2!"=="--" (
            SET RESUME_HAS_VALUE=0
        ) ELSE IF "!CHECK:~0,1!"=="-" (
            SET RESUME_HAS_VALUE=0
        ) ELSE (
            SET RESUME_HAS_VALUE=1
        )
    )
    IF "%%A"=="--resume" (
        SET HAS_RESUME=1
        SET NEXT_IS_RESUME=1
    )
    IF "%%A"=="-r" (
        SET HAS_RESUME=1
        SET NEXT_IS_RESUME=1
    )
)

IF !NEXT_IS_RESUME!==1 SET RESUME_HAS_VALUE=0

REM ── Bare --resume: launch picker ────────────────────────────────────────
IF !HAS_RESUME!==1 IF !RESUME_HAS_VALUE!==0 (
    SET "CLAUDE_PICK_RESULT=%TEMP%\claude-pick-result.tmp"
    IF EXIST "!CLAUDE_PICK_RESULT!" DEL "!CLAUDE_PICK_RESULT!" 2>nul:

    REM Run picker with no redirect — TUI needs a real console
    REM Picker writes UUID to %CLAUDE_PICK_RESULT% via env var
    powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT_DIR%claude-pick.ps1"

    IF !ERRORLEVEL! NEQ 0 (
        IF EXIST "!CLAUDE_PICK_RESULT!" DEL "!CLAUDE_PICK_RESULT!" 2>nul:
        ECHO Cancelled.
        EXIT /B 1
    )

    SET "PICKED_UUID="
    IF EXIST "!CLAUDE_PICK_RESULT!" (
        SET /P PICKED_UUID=<"!CLAUDE_PICK_RESULT!"
        DEL "!CLAUDE_PICK_RESULT!" 2>nul:
    )

    IF "!PICKED_UUID!"=="" (
        ECHO Cancelled.
        EXIT /B 1
    )

    SET REBUILT_ARGS=
    FOR %%A IN (%*) DO (
        IF "%%A"=="--resume" (
            SET REBUILT_ARGS=!REBUILT_ARGS! --resume !PICKED_UUID!
        ) ELSE IF "%%A"=="-r" (
            SET REBUILT_ARGS=!REBUILT_ARGS! --resume !PICKED_UUID!
        ) ELSE (
            SET REBUILT_ARGS=!REBUILT_ARGS! %%A
        )
    )

    IF !USE_NATIVE!==1 (
        "!RESOLVED_CLI!" !REBUILT_ARGS!
    ) ELSE (
        "!RESOLVED_NODE!" "!RESOLVED_CLI!" !REBUILT_ARGS!
    )
    EXIT /B !ERRORLEVEL!
)

REM ── Normal path: resolve aliases ────────────────────────────────────────
SET RESOLVED_ARGS=
SET NEXT_IS_RESUME=0

FOR %%A IN (%*) DO (
    IF !NEXT_IS_RESUME!==1 (
        SET NEXT_IS_RESUME=0
        SET RESUME_VAL=%%A
        REM Check if it looks like a UUID (contains dashes and hex chars)
        ECHO %%A | FINDSTR /R "[0-9a-f]*-[0-9a-f]*-[0-9a-f]*-[0-9a-f]*-[0-9a-f]*" >nul: 2>&1
        IF ERRORLEVEL 1 (
            REM Not a UUID — resolve alias via PowerShell
            IF EXIST "%ALIAS_FILE%" (
                FOR /F "usebackq delims=" %%R IN (`powershell -NoProfile -ExecutionPolicy Bypass -Command "$a=(Get-Content '%ALIAS_FILE%' -Raw|ConvertFrom-Json); if($a.PSObject.Properties.Name -contains '%%A'){$a.'%%A'}else{'%%A'}"`) DO SET RESUME_VAL=%%R
            )
        )
        SET RESOLVED_ARGS=!RESOLVED_ARGS! !RESUME_VAL!
    ) ELSE (
        SET RESOLVED_ARGS=!RESOLVED_ARGS! %%A
        IF "%%A"=="--resume" SET NEXT_IS_RESUME=1
        IF "%%A"=="-r" SET NEXT_IS_RESUME=1
    )
)

IF !USE_NATIVE!==1 (
    "!RESOLVED_CLI!" %RESOLVED_ARGS%
) ELSE (
    "!RESOLVED_NODE!" "!RESOLVED_CLI!" %RESOLVED_ARGS%
)

EXIT /B %ERRORLEVEL%
