#include <QApplication>
#include <QWizard>
#include <QWizardPage>
#include <QLabel>
#include <QVBoxLayout>
#include <QHBoxLayout>
#include <QRadioButton>
#include <QButtonGroup>
#include <QLineEdit>
#include <QPushButton>
#include <QFileDialog>
#include <QCheckBox>
#include <QGroupBox>
#include <QProcess>
#include <QDir>
#include <QFile>
#include <QTextStream>
#include <QMessageBox>
#include <QFont>
#include <QStyle>
#include <QStyleFactory>

// ── Detect Claude Code ──────────────────────────────────────────────────

struct Detection {
    QString type;    // "npm" or "native"
    QString display;
    QString path;
    QString nodeExe;
};

static QList<Detection> findClaudeCLI() {
    QList<Detection> results;

    // Check npm install
    QString appdata = QDir::fromNativeSeparators(qEnvironmentVariable("APPDATA"));
    QString npmCli = appdata + "/npm/node_modules/@anthropic-ai/claude-code/cli.js";
    if (QFile::exists(npmCli)) {
        QString npmNode = appdata + "/npm/node.exe";
        Detection d;
        d.type = "npm";
        d.display = "npm (Node.js)";
        d.path = QDir::toNativeSeparators(npmCli);
        d.nodeExe = QFile::exists(npmNode) ? QDir::toNativeSeparators(npmNode) : "node.exe";
        results.append(d);
    }

    // Check native binary on PATH
    QProcess proc;
    proc.start("where", QStringList() << "claude.exe");
    proc.waitForFinished(3000);
    QString output = QString::fromLocal8Bit(proc.readAllStandardOutput()).trimmed();
    for (const QString &line : output.split('\n', Qt::SkipEmptyParts)) {
        QString p = line.trimmed();
        if (p.endsWith(".exe", Qt::CaseInsensitive) && QFile::exists(p)) {
            // Skip npm shims
            if (p.endsWith(".cmd", Qt::CaseInsensitive)) continue;
            Detection d;
            d.type = "native";
            d.display = "Native binary";
            d.path = p;
            results.append(d);
        }
    }

    // Check common native locations
    QString home = QDir::homePath();
    QStringList commonPaths = {
        home + "/.claude/local/claude.exe",
        qEnvironmentVariable("LOCALAPPDATA") + "/Programs/claude/claude.exe",
        "C:/Program Files/Claude/claude.exe"
    };
    for (const QString &cp : commonPaths) {
        QString native = QDir::toNativeSeparators(cp);
        if (QFile::exists(native)) {
            bool already = false;
            for (const auto &r : results) {
                if (r.path == native) { already = true; break; }
            }
            if (!already) {
                Detection d;
                d.type = "native";
                d.display = "Native binary";
                d.path = native;
                results.append(d);
            }
        }
    }
    return results;
}

// ── Page 1: Welcome ─────────────────────────────────────────────────────

class WelcomePage : public QWizardPage {
public:
    WelcomePage(QWidget *parent = nullptr) : QWizardPage(parent) {
        setTitle("Session Alias Toolkit");
        setSubTitle("for Claude Code");

        auto *layout = new QVBoxLayout;
        auto *desc = new QLabel(
            "This installs a lightweight set of scripts that add:\n\n"
            "  - Session aliasing (friendly names for sessions)\n"
            "  - Visual session picker (arrow-key TUI)\n"
            "  - Context hints (keyword tags per session)\n\n"
            "Works with both npm and native Claude Code installs.\n"
            "Supports PowerShell and cmd.exe."
        );
        desc->setWordWrap(true);
        layout->addWidget(desc);
        layout->addStretch();
        setLayout(layout);
    }
};

// ── Page 2: Install Mode ────────────────────────────────────────────────

class ModePage : public QWizardPage {
    Q_OBJECT
public:
    QRadioButton *rbWrapper, *rbStandalone;

    ModePage(QWidget *parent = nullptr) : QWizardPage(parent) {
        setTitle("Choose Install Mode");

        auto *layout = new QVBoxLayout;

        rbWrapper = new QRadioButton("Full integration  (Wrapper mode)");
        rbWrapper->setChecked(true);
        QFont boldFont = rbWrapper->font();
        boldFont.setBold(true);
        rbWrapper->setFont(boldFont);
        layout->addWidget(rbWrapper);

        auto *wrapDesc = new QLabel(
            "Adds a thin wrapper around the 'claude' command. Typing "
            "'claude --resume' opens the session picker. Aliases and "
            "hints work automatically. All other Claude commands "
            "pass through unchanged."
        );
        wrapDesc->setWordWrap(true);
        wrapDesc->setIndent(24);
        wrapDesc->setStyleSheet("color: gray;");
        layout->addWidget(wrapDesc);

        layout->addSpacing(16);

        rbStandalone = new QRadioButton("Tools only  (Standalone mode)");
        rbStandalone->setFont(boldFont);
        layout->addWidget(rbStandalone);

        auto *soloDesc = new QLabel(
            "Installs 'claude-pick' and 'claude-alias' as separate "
            "commands. Does NOT touch or replace the 'claude' "
            "command in any way. You run the picker yourself:\n"
            "    claude --resume $(claude-pick)"
        );
        soloDesc->setWordWrap(true);
        soloDesc->setIndent(24);
        soloDesc->setStyleSheet("color: gray;");
        layout->addWidget(soloDesc);

        layout->addStretch();

        auto *safeLbl = new QLabel(
            "Not sure? Choose 'Tools only'. You can switch to Full integration "
            "later by re-running the installer."
        );
        safeLbl->setWordWrap(true);
        safeLbl->setStyleSheet("color: gray; font-style: italic;");
        layout->addWidget(safeLbl);

        setLayout(layout);

        registerField("wrapperMode", rbWrapper);
    }
};

// ── Page 3: CLI Detection (wrapper mode only) ───────────────────────────

class DetectPage : public QWizardPage {
    Q_OBJECT
public:
    QLineEdit *pathEdit;
    QRadioButton *rbNpm, *rbNative;
    QLabel *statusLabel;
    QGroupBox *manualGroup;
    QPushButton *browseBtn;
    bool detected = false;
    Detection det;

    DetectPage(QWidget *parent = nullptr) : QWizardPage(parent) {
        setTitle("Claude Code Location");
        setSubTitle("The wrapper needs to know where Claude Code is installed.");

        auto *layout = new QVBoxLayout;

        statusLabel = new QLabel("Searching...");
        layout->addWidget(statusLabel);

        pathEdit = new QLineEdit;
        pathEdit->setFont(QFont("Consolas", 9));
        layout->addWidget(pathEdit);

        layout->addSpacing(12);

        manualGroup = new QGroupBox("Installation type");
        auto *grpLayout = new QVBoxLayout;
        rbNpm = new QRadioButton("npm - path to cli.js file");
        rbNative = new QRadioButton("Native - path to claude.exe binary");
        rbNpm->setChecked(true);
        grpLayout->addWidget(rbNpm);
        grpLayout->addWidget(rbNative);
        manualGroup->setLayout(grpLayout);
        layout->addWidget(manualGroup);

        browseBtn = new QPushButton("Browse...");
        connect(browseBtn, &QPushButton::clicked, this, &DetectPage::onBrowse);
        layout->addWidget(browseBtn);

        layout->addStretch();

        auto *hint = new QLabel(
            "npm default: %APPDATA%\\npm\\node_modules\\@anthropic-ai\\claude-code\\cli.js\n"
            "Native: wherever you installed claude.exe"
        );
        hint->setWordWrap(true);
        hint->setStyleSheet("color: gray; font-size: 9px;");
        layout->addWidget(hint);

        setLayout(layout);

        registerField("cliPath*", pathEdit);
    }

    void initializePage() override {
        bool isWrapper = field("wrapperMode").toBool();
        if (!isWrapper) return;

        auto results = findClaudeCLI();
        if (!results.isEmpty()) {
            det = results.first();
            detected = true;
            pathEdit->setText(det.path);
            if (det.type == "native") rbNative->setChecked(true);
            else rbNpm->setChecked(true);
            statusLabel->setText(
                QString("Detected: %1\nIs this correct? If not, change the path below.")
                .arg(det.display)
            );
        } else {
            statusLabel->setText("Could not auto-detect Claude Code. Please specify the path below.");
        }
    }

    bool isComplete() const override {
        return !pathEdit->text().isEmpty();
    }

    bool validatePage() override {
        if (!QFile::exists(pathEdit->text())) {
            QMessageBox::warning(this, "Invalid Path", "File not found. Please enter a valid path.");
            return false;
        }
        return true;
    }

    // Skip this page in standalone mode
    int nextId() const override {
        return QWizardPage::nextId();
    }

private slots:
    void onBrowse() {
        QString filter = rbNpm->isChecked()
            ? "CLI script (cli.js);;All files (*.*)"
            : "Executable (*.exe);;All files (*.*)";
        QString title = rbNpm->isChecked()
            ? "Select Claude Code cli.js"
            : "Select claude.exe";
        QString file = QFileDialog::getOpenFileName(this, title, QString(), filter);
        if (!file.isEmpty()) pathEdit->setText(QDir::toNativeSeparators(file));
    }
};

// ── Page 4: Install Location ────────────────────────────────────────────

class LocationPage : public QWizardPage {
    Q_OBJECT
public:
    QLineEdit *locEdit;
    QCheckBox *chkPath;

    LocationPage(QWidget *parent = nullptr) : QWizardPage(parent) {
        setTitle("Install Location");

        auto *layout = new QVBoxLayout;

        layout->addWidget(new QLabel("Scripts will be installed to:"));

        auto *browseRow = new QHBoxLayout;
        locEdit = new QLineEdit(QDir::toNativeSeparators(QDir::homePath() + "/bin"));
        locEdit->setFont(QFont("Consolas", 9));
        browseRow->addWidget(locEdit);
        auto *browseBtn = new QPushButton("Browse...");
        connect(browseBtn, &QPushButton::clicked, this, &LocationPage::onBrowse);
        browseRow->addWidget(browseBtn);
        layout->addLayout(browseRow);

        layout->addSpacing(8);

        chkPath = new QCheckBox("Add install directory to my user PATH (recommended)");
        chkPath->setChecked(true);
        layout->addWidget(chkPath);

        layout->addSpacing(12);

        bool isWrapper = true; // will be updated in initializePage
        auto *note = new QLabel(
            "When this directory is on your PATH, the toolkit commands "
            "are available from any terminal session."
        );
        note->setWordWrap(true);
        note->setStyleSheet("color: gray;");
        layout->addWidget(note);

        layout->addStretch();
        setLayout(layout);

        registerField("installDir", locEdit);
        registerField("addToPath", chkPath);
    }

private slots:
    void onBrowse() {
        QString dir = QFileDialog::getExistingDirectory(this, "Choose install directory", locEdit->text());
        if (!dir.isEmpty()) locEdit->setText(QDir::toNativeSeparators(dir));
    }
};

// ── Page 5: Install + Done ──────────────────────────────────────────────

class DonePage : public QWizardPage {
public:
    QLabel *resultLabel;

    DonePage(QWidget *parent = nullptr) : QWizardPage(parent) {
        setTitle("Installation Complete");

        auto *layout = new QVBoxLayout;
        resultLabel = new QLabel;
        resultLabel->setWordWrap(true);
        resultLabel->setFont(QFont("Consolas", 9));
        resultLabel->setTextInteractionFlags(Qt::TextSelectableByMouse);
        layout->addWidget(resultLabel);
        layout->addStretch();
        setLayout(layout);
    }

    void initializePage() override {
        bool wrapperMode = field("wrapperMode").toBool();
        QString installDir = field("installDir").toString();
        bool addToPath = field("addToPath").toBool();
        QString cliPath = field("cliPath").toString();

        QStringList errors;

        // Create install directory
        QDir dir(installDir);
        if (!dir.exists()) dir.mkpath(".");

        // Find source bin directory (next to the exe)
        QString exeDir = QCoreApplication::applicationDirPath();
        QString srcBin = exeDir + "/bin";

        // Copy scripts
        QStringList scripts;
        if (wrapperMode) {
            scripts << "claude.ps1" << "claude.cmd" << "claude-pick.ps1" << "claude-alias.ps1";
        } else {
            scripts << "claude-pick.ps1" << "claude-alias.ps1";
        }

        for (const QString &s : scripts) {
            QString src = srcBin + "/" + s;
            QString dst = installDir + "/" + s;
            if (QFile::exists(src)) {
                QFile::remove(dst);
                if (!QFile::copy(src, dst))
                    errors << ("Failed to copy: " + s);
            } else {
                errors << ("Missing source file: " + s);
            }
        }

        // Write toolkit.env (wrapper mode only)
        if (wrapperMode && !cliPath.isEmpty()) {
            QFile envFile(installDir + "/toolkit.env");
            if (envFile.open(QIODevice::WriteOnly | QIODevice::Text)) {
                QTextStream out(&envFile);
                out << "# Session Alias Toolkit - Configuration\n";
                out << "# Generated by installer.\n\n";

                // Determine type from the detect page
                // Simple heuristic: if path ends in .js, it's npm
                if (cliPath.endsWith(".js", Qt::CaseInsensitive)) {
                    QString appdata = qEnvironmentVariable("APPDATA");
                    QString npmNode = appdata + "\\npm\\node.exe";
                    QString nodeExe = QFile::exists(npmNode) ? npmNode : "node.exe";
                    out << "INSTALL_TYPE=npm\n";
                    out << "NODE_EXE=" << nodeExe << "\n";
                    out << "CLI_JS=" << cliPath << "\n";
                } else {
                    out << "INSTALL_TYPE=native\n";
                    out << "CLAUDE_EXE=" << cliPath << "\n";
                }
                envFile.close();
            }
        }

        // Create alias file if needed
        QString aliasFile = QDir::homePath() + "/.claude-aliases.json";
        if (!QFile::exists(aliasFile)) {
            QFile af(aliasFile);
            if (af.open(QIODevice::WriteOnly | QIODevice::Text)) {
                af.write("{}");
                af.close();
            }
        }

        // Add to PATH
        if (addToPath) {
            QProcess proc;
            QString cmd = QString(
                "[Environment]::GetEnvironmentVariable('PATH','User') -split ';' | "
                "ForEach-Object { $_.TrimEnd('\\') } | "
                "Where-Object { $_ -ne '%1' } | "
                "ForEach-Object { $_ } | "
                "Set-Variable parts; "
                "$newPath = '%1;' + ($parts -join ';'); "
                "[Environment]::SetEnvironmentVariable('PATH', $newPath, 'User')"
            ).arg(installDir.replace("/", "\\"));
            proc.start("powershell", QStringList() << "-NoProfile" << "-Command" << cmd);
            proc.waitForFinished(5000);
        }

        // Build summary
        QString mode = wrapperMode ? "Full integration" : "Standalone tools";
        QString summary = "Installed to: " + installDir + "\n"
            "Mode: " + mode + "\n\n";

        if (errors.isEmpty()) {
            summary += "Usage:\n";
            if (wrapperMode) {
                summary += "  claude --resume            Open session picker\n";
                summary += "  claude --resume myalias    Resume by alias\n\n";
            } else {
                summary += "  claude-pick                Open session picker\n";
                summary += "  claude --resume $(claude-pick)\n\n";
            }
            summary += "Alias management:\n";
            summary += "  claude-alias add <name> <uuid>\n";
            summary += "  claude-alias hint <name> \"tag1, tag2\"\n\n";
            if (addToPath) summary += "PATH updated. Restart your terminal.";
        } else {
            summary += "Completed with errors:\n" + errors.join("\n");
        }

        resultLabel->setText(summary);
    }
};

// ── Main ────────────────────────────────────────────────────────────────

class InstallerWizard : public QWizard {
public:
    enum { Page_Welcome, Page_Mode, Page_Detect, Page_Location, Page_Done };

    InstallerWizard(QWidget *parent = nullptr) : QWizard(parent) {
        setWindowTitle("Session Alias Toolkit - Installer");
        setWizardStyle(QWizard::ModernStyle);
        setMinimumSize(560, 420);

        setPage(Page_Welcome, new WelcomePage);
        setPage(Page_Mode, new ModePage);
        setPage(Page_Detect, new DetectPage);
        setPage(Page_Location, new LocationPage);
        setPage(Page_Done, new DonePage);
    }

    int nextId() const override {
        switch (currentId()) {
        case Page_Mode: {
            // Skip detection page in standalone mode
            bool wrapper = field("wrapperMode").toBool();
            return wrapper ? Page_Detect : Page_Location;
        }
        case Page_Done:
            return -1;
        default:
            return QWizard::nextId();
        }
    }
};

int main(int argc, char *argv[]) {
    QApplication app(argc, argv);
    app.setStyle(QStyleFactory::create("Fusion"));

    // Dark palette for Fusion style
    QPalette darkPalette;
    darkPalette.setColor(QPalette::Window, QColor(30, 30, 30));
    darkPalette.setColor(QPalette::WindowText, QColor(220, 220, 220));
    darkPalette.setColor(QPalette::Base, QColor(42, 42, 42));
    darkPalette.setColor(QPalette::AlternateBase, QColor(50, 50, 50));
    darkPalette.setColor(QPalette::ToolTipBase, QColor(220, 220, 220));
    darkPalette.setColor(QPalette::ToolTipText, QColor(220, 220, 220));
    darkPalette.setColor(QPalette::Text, QColor(220, 220, 220));
    darkPalette.setColor(QPalette::Button, QColor(50, 50, 50));
    darkPalette.setColor(QPalette::ButtonText, QColor(220, 220, 220));
    darkPalette.setColor(QPalette::BrightText, Qt::white);
    darkPalette.setColor(QPalette::Link, QColor(80, 160, 220));
    darkPalette.setColor(QPalette::Highlight, QColor(60, 120, 180));
    darkPalette.setColor(QPalette::HighlightedText, Qt::white);
    darkPalette.setColor(QPalette::Disabled, QPalette::Text, QColor(100, 100, 100));
    darkPalette.setColor(QPalette::Disabled, QPalette::ButtonText, QColor(100, 100, 100));
    app.setPalette(darkPalette);

    InstallerWizard wizard;
    wizard.show();

    return app.exec();
}

#include "main.moc"
