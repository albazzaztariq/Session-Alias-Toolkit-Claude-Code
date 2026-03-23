#!/usr/bin/env pwsh
# Claude Session Picker — TUI session browser
# Up/Down to navigate, Enter to select, D to delete, Esc to cancel

param(
    [string]$ProjectDir
)

$aliasFile = "$env:USERPROFILE\.claude-aliases.json"
$projectsRoot = "$env:USERPROFILE\.claude\projects"

if (-not $ProjectDir) {
    $cwd = (Get-Location).Path
    $dirName = $cwd.Replace('\', '-').Replace('/', '-').Replace(':', '-')
    $ProjectDir = Join-Path $projectsRoot $dirName
}

if (-not (Test-Path $ProjectDir)) {
    Write-Host "No sessions found for this project." -ForegroundColor Red
    exit 1
}

# ── Load aliases (reversed: uuid -> alias) ────────────────────────────────
$uuidToAlias = @{}
if (Test-Path $aliasFile) {
    try {
        $aliases = Get-Content $aliasFile -Raw | ConvertFrom-Json
        foreach ($prop in $aliases.PSObject.Properties) {
            $uuidToAlias[$prop.Value] = $prop.Name
        }
    } catch {}
}

# ── Auto-generate context hints ──────────────────────────────────────────

$hintsFile = Join-Path $ProjectDir "session-hints.json"

# stopwords-iso English (700+) + dev/OS terms. Used for TF-IDF filtering.
$script:StopWords = [System.Collections.Generic.HashSet[string]]::new([string[]](@(
    'able','about','above','abroad','according','accordingly','across','actually','added',
    'after','afterwards','again','against','ago','ahead','almost','alone','along','alongside',
    'already','also','although','always','amid','amidst','among','amongst','amount','and',
    'announce','another','any','anybody','anyhow','anymore','anyone','anything','anyway',
    'anyways','anywhere','apart','apparently','appear','appreciate','appropriate','are',
    'around','aside','ask','asked','asking','asks','associated','available','away','awfully',
    'back','backed','backing','backs','backward','backwards','became','because','become',
    'becomes','becoming','been','before','beforehand','began','begin','beginning','beginnings',
    'begins','behind','being','beings','believe','below','beside','besides','best','better',
    'between','beyond','big','both','bottom','brief','briefly','but','call','came','can',
    'cannot','caption','case','cases','cause','causes','certain','certainly','changes','clear',
    'clearly','come','comes','concerning','consequently','consider','considering','contain',
    'containing','contains','corresponding','could','course','currently','dare','date','dear',
    'definitely','describe','described','despite','detail','did','differ','different',
    'differently','directly','does','doing','done','down','downed','downing','downs',
    'downwards','due','during','each','early','effect','eight','eighty','either','eleven',
    'else','elsewhere','empty','end','ended','ending','ends','enough','entirely','especially',
    'even','evenly','ever','evermore','every','everybody','everyone','everything','everywhere',
    'exactly','example','except','face','faces','fact','facts','fairly','far','farther','felt',
    'few','fewer','fifteen','fifth','fifty','fill','find','finds','fire','first','five','fix',
    'followed','following','follows','for','forever','former','formerly','forth','forty',
    'forward','found','four','free','from','front','full','fully','further','furthered',
    'furthering','furthermore','furthers','gave','general','generally','get','gets','getting',
    'give','given','gives','giving','goes','going','gone','good','goods','got','gotten',
    'great','greater','greatest','greetings','group','grouped','grouping','groups','had',
    'half','happens','hardly','has','have','having','hed','hell','hello','help','hence','her',
    'here','hereafter','hereby','herein','hereupon','hers','herself','hes','high','higher',
    'highest','him','himself','his','hither','home','hopefully','how','howbeit','however',
    'hundred','ignored','immediate','immediately','importance','important','inc','indeed',
    'index','indicate','indicated','indicates','information','inner','inside','insofar',
    'instead','interest','interested','interesting','interests','into','invention','inward',
    'its','itself','just','keep','keeps','kept','keys','kind','knew','know','known','knows',
    'large','largely','last','lately','later','latest','latter','latterly','least','length',
    'less','lest','let','lets','like','liked','likely','likewise','line','little','long',
    'longer','longest','look','looking','looks','low','lower','made','mainly','make','makes',
    'making','man','many','may','maybe','mean','means','meantime','meanwhile','member',
    'members','men','merely','might','mill','million','mine','minus','miss','more','moreover',
    'most','mostly','move','much','mug','must','myself','name','namely','near','nearly',
    'necessarily','necessary','need','needed','needing','needs','neither','never','nevertheless',
    'new','newer','newest','next','nine','ninety','nobody','non','none','nonetheless','noone',
    'nor','normally','not','noted','nothing','notwithstanding','novel','now','nowhere','number',
    'numbers','obtain','obtained','obviously','off','often','okay','old','older','oldest',
    'once','one','ones','only','onto','open','opened','opening','opens','opposite','order',
    'ordered','ordering','orders','other','others','otherwise','ought','our','ours','ourselves',
    'out','outside','over','overall','owing','own','page','pages','part','parted','particular',
    'particularly','parting','parts','past','per','perhaps','place','placed','places','please',
    'plus','point','pointed','pointing','points','poorly','possible','possibly','potentially',
    'predominantly','present','presented','presenting','presents','presumably','previously',
    'primarily','probably','problem','problems','promptly','proud','provided','provides','put',
    'puts','que','quickly','quite','ran','rather','readily','really','reasonably','recent',
    'recently','regarding','regardless','regards','related','relatively','research','reserved',
    'respectively','resulted','resulting','results','right','ring','room','rooms','round',
    'run','said','same','saw','say','saying','says','second','secondly','seconds','section',
    'see','seeing','seem','seemed','seeming','seems','seen','sees','self','selves','sensible',
    'sent','serious','seriously','seven','seventy','several','shall','she','shed','shell',
    'shes','should','show','showed','showing','shown','shows','side','sides','significant',
    'significantly','similar','similarly','since','sincere','site','six','sixty','slightly',
    'small','smaller','smallest','some','somebody','someday','somehow','someone','something',
    'sometime','sometimes','somewhat','somewhere','soon','sorry','specifically','specified',
    'specify','specifying','state','states','still','stop','strongly','substantially',
    'successfully','such','sufficiently','suggest','sup','sure','system','take','taken',
    'taking','tell','ten','tends','test','text','than','thank','thanks','that','thats','the',
    'their','theirs','them','themselves','then','thence','there','thereafter','thereby',
    'therefore','therein','thereof','thereupon','these','they','theyd','theyll','theyre',
    'theyve','thick','thin','thing','things','think','thinks','third','thirty','this',
    'thorough','thoroughly','those','thou','though','thought','thoughts','thousand','three',
    'through','throughout','thru','thus','till','tip','together','too','took','top','toward',
    'towards','tried','tries','truly','try','trying','turn','turned','turning','turns',
    'twelve','twenty','twice','two','under','underneath','unfortunately','unless','unlike',
    'unlikely','until','unto','upon','upwards','use','used','useful','uses','using','usually',
    'value','various','very','via','want','wanted','wanting','wants','was','way','ways',
    'well','wells','went','were','what','whatever','whats','when','whence','whenever','where',
    'whereafter','whereas','whereby','wherein','whereupon','wherever','whether','which',
    'whichever','while','whilst','whither','who','whoever','whole','whom','whomever','whose',
    'why','widely','will','willing','wish','with','within','without','wont','wonder','words',
    'work','worked','working','works','world','would','wouldnt','year','years','yes','yet',
    'you','youd','youll','young','younger','youngest','your','youre','yours','yourself',
    'yourselves','youve','zero',
    # Dev/OS noise — always meaningless as hints
    'file','files','code','error','errors','output','input','data','path','string','null',
    'true','false','undefined','function','return','class','import','export','const','var',
    'type','message','result','tool','command','script','config','version','module',
    'package','param','args','debug','print','log','console','read','write','edit','save',
    'load','send','check','update','create','delete','remove','add','set','directory',
    'folder','install','run','running','test','testing','build','copy','moved','source',
    'default','option','options','setting','settings','entry','format','object','array',
    'list','item','items','block','blocks','content','context','handler','process',
    'users','user','appdata','roaming','local','onedrive','documents','computing','desktop',
    'downloads','programdata','windows','system32','temp','node_modules','packages','projects',
    'subagents','shelved','bin','lib','src','dist','obj','vendor',
    'claude','powershell','terminal','bash','shell','cmd','npm','node','git','python','pip',
    'exe','dll','json','yaml','html','css','stdout','stderr','stdin','env','usr','div','span',
    'pre','img','href','src','class','style','table','thead','tbody','form','button','label',
    'section','header','footer','nav','main','link','meta','head','body','video','audio',
    'canvas','select','textarea','input','none','auto','inherit','inline','margin','padding',
    'border','width','height','display','position','float','color','font','background',
    'overflow','opacity','visibility','align','wrap','flex','grid','column','row','cell',
    'dont','cant','wont','didnt','doesnt','isnt','arent','wasnt','werent','havent','hasnt',
    'hadnt','shouldnt','wouldnt','couldnt','yeah','hey','gonna','wanna','gotta','heres',
    'theres','whats','thats','its',
    # Dev conversation — generic words in any Claude Code / coding session
    'agent','agents','task','tasks','status','notification','notifications','message',
    'messages','tool','tools','quote','quotes','start','started','starting','stop','stopped',
    'bye','goodbye','caveat','caveats','conversation','session','sessions','prompt','prompts',
    'response','responses','completion','model','models','context','window','token','tokens',
    'permission','permissions','approve','approved','deny','denied','accept','reject',
    'callback','callbacks','endpoint','endpoints','middleware','pipeline','workflow',
    'method','methods','variable','variables','parameter','parameters','property','properties',
    'interface','interfaces','protocol','implementation','specification','documentation',
    'request','requests','server','client','database','query','queries','schema','migration',
    'component','components','template','templates','container','wrapper','wrappers',
    'instance','instances','exception','exceptions','warning','warnings','assertion',
    'validation','authentication','authorization','branch','branches','commit','commits',
    'merge','merged','rebase','compile','compiled','runtime','framework','library',
    'dependency','dependencies','buffer','cache','queue','stack','regex','pattern','patterns',
    'match','matches','parse','parsed','parser','parsing','serialize','header','headers',
    'modal','popup','upload','download','stream','chunk','batch','service','services',
    'hook','hooks','listener','listeners','observer','cursor','offset','scope','namespace',
    'registry','fixture','mock','stub','flag','flags','toggle','render','rendered','rendering',
    'route','routes','router','controller','controllers','payload','annotation','decorator',
    'attribute','attributes','modifier','accessor','async','await','promise','promises',
    'trigger','triggered','invoke','execute','executed','spawn','running','process','handle',
    'handler','handlers','event','events','action','actions','dispatch','emit','subscribe',
    'publish','broadcast','notify','resolve','resolved','wrapper','standard','existing',
    'current','previous','original','expected','actual','correct','incorrect','valid','invalid',
    'enabled','disabled','active','inactive','visible','hidden','selected','focused','clicked',
    'pressed','submitted','loaded','saved','deleted','updated','created','changed','added',
    'removed','fixed','broken','missing','extra','duplicate','empty','full','ready','pending',
    'complete','completed','failed','passed','skipped','ignored','blocked','allowed','denied',
    'supported','unsupported','deprecated','obsolete','legacy','modern','custom','specific',
    'generic','global','local','internal','external','public','private','static','dynamic',
    'manual','automatic','inline','standalone','native','virtual','abstract','concrete',
    'output','input','retrieve','retrieved','fetched','returned','passed','received','sent',
    'called','invoked','applied','converted','formatted','generated','produced','consumed',
    'setup','cleanup','init','configure','configured','register','registered','bind','bound',
    'connect','connected','disconnect','attach','detach','enable','disable','activate',
    'issue','issues','release','releases','patch','fixes','fixed','breaking','minor','major',
    'feature','features','enhancement','refactor','cleanup','hotfix','workaround',
    'link','links','reference','references','pointer','pointers','entry','entries',
    'record','records','field','fields','slot','slots','bucket','chunk','segment','section',
    'node','nodes','edge','leaf','root','parent','child','children','sibling','ancestor',
    'sign','signed','unsigned','byte','bytes','char','chars','int','long','double','bool',
    'struct','enum','array','map','dict','tuple','pair','vector','matrix','bitwise',
    'summary','summaries','exit','exited','quit','abort','retry','cancel','cancelled',
    'resume','resumed','dictionary',
    'confirm','confirmed','confirmation','dialog','dialogue','window','panel','pane',
    'filename','filenames','filepath','folder','subfolder','subdirectory','workspace',
    'snippet','snippets','example','examples','sample','samples','demo','demos','tutorial',
    'overview','intro','introduction','conclusion','appendix','figure','table','diagram') +
    @($env:USERNAME.ToLower())))

# Scan a session for unique words (for cross-session IDF)
function Get-SessionWordSet {
    param([string]$JsonlPath)
    $words = [System.Collections.Generic.HashSet[string]]::new()
    $lines = Get-Content $JsonlPath -TotalCount 20 -ErrorAction SilentlyContinue
    if (-not $lines) { return $words }
    foreach ($line in $lines) {
        try {
            $obj = $line | ConvertFrom-Json
            if ($obj.type -eq 'user' -and $obj.message) {
                $c = $obj.message.content
                $text = ""
                if ($c -is [string]) { $text = $c }
                elseif ($c -is [array]) {
                    foreach ($b in $c) { if ($b.type -eq 'text' -and $b.text) { $text += " $($b.text)" } }
                }
                foreach ($m in [regex]::Matches($text, '\b[A-Za-z][A-Za-z0-9]{2,}\b')) {
                    $lower = $m.Value.ToLower()
                    if (-not $script:StopWords.Contains($lower)) { $words.Add($lower) | Out-Null }
                }
            }
        } catch {}
    }
    return $words
}

function Generate-SessionHints {
    param(
        [string]$JsonlPath,
        [hashtable]$WordSessionCount,
        [int]$TotalSessions,
        [int]$MaxHints = 3
    )

    $head = Get-Content $JsonlPath -TotalCount 50 -ErrorAction SilentlyContinue
    $tail = Get-Content $JsonlPath -Tail 30 -ErrorAction SilentlyContinue
    $sampleLines = @()
    if ($head) { $sampleLines += $head }
    if ($tail) { $sampleLines += $tail }
    if ($sampleLines.Count -eq 0) { return @() }

    $freq = @{}
    $userMsgIdx = 0

    foreach ($line in $sampleLines) {
        try {
            $obj = $line | ConvertFrom-Json
            if ($obj.type -eq 'user' -and $obj.message) {
                $c = $obj.message.content
                $texts = @()
                if ($c -is [string] -and $c.Length -gt 0) { $texts += $c }
                elseif ($c -is [array]) {
                    foreach ($b in $c) {
                        if ($b.type -eq 'text' -and $b.text) { $texts += $b.text }
                    }
                }
                if ($texts.Count -gt 0) {
                    $userMsgIdx++
                    $weight = if ($userMsgIdx -le 3) { 4 } else { 1 }
                    foreach ($text in $texts) {
                        foreach ($m in [regex]::Matches($text, '\b[A-Za-z][A-Za-z0-9]{2,}\b')) {
                            $w = $m.Value
                            $lower = $w.ToLower()
                            if ($script:StopWords.Contains($lower)) { continue }
                            if ($lower.Length -lt 4 -and $w[0] -cmatch '[a-z]') { continue }
                            if ($lower -match '[0-9]') { continue }
                            if (-not $freq.ContainsKey($lower)) {
                                $freq[$lower] = @{ Count = 0; RawCount = 0; Display = $w }
                            }
                            $freq[$lower].Count += $weight
                            $freq[$lower].RawCount++
                            if ($w[0] -cmatch '[A-Z]') { $freq[$lower].Display = $w }
                        }
                    }
                }
            }
        } catch {}
    }

    if ($freq.Count -eq 0) { return @() }

    # TF-IDF: words unique to THIS session score highest
    $scored = @{}
    foreach ($entry in $freq.GetEnumerator()) {
        $key     = $entry.Key
        $tf      = $entry.Value.Count
        $raw     = $entry.Value.RawCount
        $display = $entry.Value.Display

        # Must appear at least twice (kills one-off mentions)
        if ($raw -lt 2) { continue }

        $sessionsWithWord = if ($WordSessionCount.ContainsKey($key)) { $WordSessionCount[$key] } else { 1 }
        $idf = [Math]::Log(($TotalSessions + 1) / ($sessionsWithWord + 0.5))
        $idf = [Math]::Max(0.1, $idf)

        $capBoost = if ($display.Length -gt 0 -and $display[0] -cmatch '[A-Z]') { 2.0 } else { 1.0 }

        $scored[$key] = @{ Score = $tf * $idf * $capBoost; Display = $display }
    }

    $top = $scored.GetEnumerator() | Sort-Object { $_.Value.Score } -Descending |
           Select-Object -First $MaxHints
    return @($top | ForEach-Object { $_.Value.Display })
}

# Load existing hints (handle both old array format and new object format)
$hintsRaw = $null
if (Test-Path $hintsFile) {
    try { $hintsRaw = Get-Content $hintsFile -Raw | ConvertFrom-Json } catch {}
}
if (-not $hintsRaw) { $hintsRaw = New-Object PSObject }

# Check which sessions need hint generation
$jsonlFiles = Get-ChildItem -Path $ProjectDir -Filter "*.jsonl" -ErrorAction SilentlyContinue
$needsUpdate = @()

foreach ($f in $jsonlFiles) {
    $uuid = $f.BaseName
    $entry = $null
    if ($hintsRaw.PSObject.Properties.Name -contains $uuid) { $entry = $hintsRaw.$uuid }

    $needsGen = $false
    if (-not $entry) {
        $needsGen = $true
    } elseif ($entry -is [array]) {
        $needsGen = $true
    } elseif ($entry.manual -eq $true) {
        $needsGen = $false
    } elseif (-not $entry.generated) {
        $needsGen = $true
    } else {
        try {
            $genTime = [DateTime]::Parse($entry.generated)
            if ($f.LastWriteTime -gt $genTime) { $needsGen = $true }
        } catch { $needsGen = $true }
    }

    if ($needsGen) { $needsUpdate += $f }
}

if ($needsUpdate.Count -gt 0) {
    Write-Host " Generating hints..." -ForegroundColor DarkGray -NoNewline

    # Build cross-session word frequency for TF-IDF
    $wordSessionCount = @{}
    foreach ($f in $jsonlFiles) {
        $wordSet = Get-SessionWordSet $f.FullName
        foreach ($w in $wordSet) {
            if ($wordSessionCount.ContainsKey($w)) { $wordSessionCount[$w]++ }
            else { $wordSessionCount[$w] = 1 }
        }
    }
    $totalSessions = $jsonlFiles.Count

    foreach ($f in $needsUpdate) {
        $keywords = Generate-SessionHints $f.FullName $wordSessionCount $totalSessions
        $newEntry = [PSCustomObject]@{ hints = $keywords; generated = (Get-Date).ToString("o") }
        $hintsRaw | Add-Member -NotePropertyName $f.BaseName -NotePropertyValue $newEntry -Force
    }
    $hintsRaw | ConvertTo-Json -Depth 3 | Set-Content $hintsFile -Encoding UTF8
    Write-Host "`r                        `r" -NoNewline
}

# Build display map from hints data
$uuidToHints = @{}
foreach ($prop in $hintsRaw.PSObject.Properties) {
    $val = $prop.Value
    if ($val -is [array]) {
        $uuidToHints[$prop.Name] = ($val -join ", ")
    } elseif ($val.hints) {
        $h = $val.hints
        if ($h -is [array]) { $uuidToHints[$prop.Name] = ($h -join ", ") }
        else { $uuidToHints[$prop.Name] = [string]$h }
    }
}

# ── Scan sessions ─────────────────────────────────────────────────────────
function Get-Sessions {
    $sessions = @()
    Get-ChildItem -Path $ProjectDir -Filter "*.jsonl" | Sort-Object LastWriteTime -Descending | ForEach-Object {
        $uuid = $_.BaseName
        $modified = $_.LastWriteTime
        $sizeKB = [math]::Round($_.Length / 1024, 0)
        $alias = if ($uuidToAlias.ContainsKey($uuid)) { $uuidToAlias[$uuid] } else { $null }
        $hints = if ($uuidToHints.ContainsKey($uuid)) { $uuidToHints[$uuid] } else { $null }
        $sessions += [PSCustomObject]@{
            UUID     = $uuid
            Alias    = $alias
            Hints    = $hints
            Modified = $modified
            SizeKB   = $sizeKB
            Path     = $_.FullName
        }
    }
    return $sessions
}

# ── Column layout ────────────────────────────────────────────────────────
function Get-Layout {
    param($sessions, [int]$width)

    $padNum = [Math]::Max(($sessions.Count).ToString().Length, 1)

    # Fixed column widths
    $uuidW = 36
    $ageW  = 8
    $sizeW = 6

    # Dynamic alias width (min = header "Alias" = 5, max = 20)
    $maxAlias = 5
    foreach ($s in $sessions) {
        if ($s.Alias -and $s.Alias.Length -gt $maxAlias) { $maxAlias = $s.Alias.Length }
    }
    $aliasW = [Math]::Min($maxAlias, 20)

    # Gaps: 1 leading + 5 x 2-char separators between 6 columns = 11
    $gaps = 11
    $used = $padNum + $aliasW + $uuidW + $ageW + $sizeW + $gaps

    # Remaining goes to hints (min 5, max 30)
    $hintsW = [Math]::Max(5, $width - $used)
    $hintsW = [Math]::Min($hintsW, 30)

    return @{
        PadNum = $padNum
        AliasW = $aliasW
        UUIDW  = $uuidW
        HintsW = $hintsW
        AgeW   = $ageW
        SizeW  = $sizeW
    }
}

# ── Pad/truncate a cell ──────────────────────────────────────────────────
function Pad {
    param([string]$text, [int]$w, [switch]$Right)
    if (-not $text) { $text = "" }
    if ($text.Length -gt $w) { $text = $text.Substring(0, $w - 1) + "~" }
    if ($Right) { return $text.PadLeft($w) }
    return $text.PadRight($w)
}

# ── Build row data ───────────────────────────────────────────────────────
function Get-RowData {
    param($session, [int]$index, $layout)

    $num = ($index + 1).ToString().PadLeft($layout.PadNum)
    $age = (Get-Date) - $session.Modified
    $ageStr = if ($age.TotalMinutes -lt 60) { "{0}m ago" -f [int]$age.TotalMinutes }
              elseif ($age.TotalHours -lt 24) { "{0}h ago" -f [int]$age.TotalHours }
              else { "{0}d ago" -f [int]$age.TotalDays }

    return @{
        Num      = $num
        Alias    = if ($session.Alias) { $session.Alias } else { "" }
        UUID     = $session.UUID
        Hints    = if ($session.Hints) { $session.Hints } else { "" }
        Age      = $ageStr
        Size     = "{0}KB" -f $session.SizeKB
        HasAlias = [bool]$session.Alias
        HasHints = [bool]$session.Hints
    }
}

# ── Write column header row ──────────────────────────────────────────────
function Write-Header {
    param($layout, [int]$width)
    $L = $layout
    $line = " " +
        (Pad "#"     $L.PadNum) + "  " +
        (Pad "Alias" $L.AliasW) + "  " +
        (Pad "UUID"  $L.UUIDW)  + "  " +
        (Pad "Hints" $L.HintsW) + "  " +
        (Pad "Activity" $L.AgeW -Right) + "  " +
        (Pad "Size"  $L.SizeW -Right)
    if ($line.Length -gt $width) { $line = $line.Substring(0, $width) }
    Write-Host $line -ForegroundColor DarkYellow
}

# ── Write one data row ───────────────────────────────────────────────────
function Write-RowContent {
    param($row, $layout, [bool]$isSelected, [int]$width)
    $L = $layout

    $numCell   = Pad $row.Num   $L.PadNum
    $aliasCell = Pad $row.Alias $L.AliasW
    $uuidCell  = Pad $row.UUID  $L.UUIDW
    $hintsCell = Pad $row.Hints $L.HintsW
    $ageCell   = Pad $row.Age   $L.AgeW  -Right
    $sizeCell  = Pad $row.Size  $L.SizeW -Right

    $fullText = " $numCell  $aliasCell  $uuidCell  $hintsCell  $ageCell  $sizeCell"
    if ($fullText.Length -lt $width) { $fullText = $fullText.PadRight($width) }
    if ($fullText.Length -gt $width) { $fullText = $fullText.Substring(0, $width) }

    if ($isSelected) {
        Write-Host "`r" -NoNewline
        Write-Host $fullText -ForegroundColor Black -BackgroundColor DarkCyan -NoNewline
    } else {
        Write-Host "`r" -NoNewline
        Write-Host " $numCell  " -NoNewline -ForegroundColor DarkGray
        if ($row.HasAlias) {
            Write-Host $aliasCell -NoNewline -ForegroundColor Green
        } else {
            Write-Host $aliasCell -NoNewline -ForegroundColor DarkGray
        }
        Write-Host "  " -NoNewline
        Write-Host $uuidCell -NoNewline -ForegroundColor White
        Write-Host "  " -NoNewline
        if ($row.HasHints) {
            Write-Host $hintsCell -NoNewline -ForegroundColor Yellow
        } else {
            Write-Host $hintsCell -NoNewline -ForegroundColor DarkGray
        }
        $tail = "  $ageCell  $sizeCell"
        Write-Host $tail -NoNewline -ForegroundColor DarkGray
    }
}

# ── Update single row in-place ───────────────────────────────────────────
function Update-Row {
    param($sessions, [int]$index, [bool]$isSelected, [int]$startLine, $layout, [int]$width)
    $pos = $startLine + $index
    if ($pos -lt 0 -or $pos -ge [Console]::BufferHeight) { return }
    [Console]::SetCursorPosition(0, $pos)
    $row = Get-RowData $sessions[$index] $index $layout
    Write-RowContent $row $layout $isSelected $width
}

# ── Main ─────────────────────────────────────────────────────────────────

$sessions = Get-Sessions
if ($sessions.Count -eq 0) {
    Write-Host "No sessions found." -ForegroundColor Red
    exit 1
}

$width    = [Console]::WindowWidth - 1
$layout   = Get-Layout $sessions $width
$selected = 0

# ── Initial draw ─────────────────────────────────────────────────────────
Write-Host ""
$headerTop = [Console]::CursorTop
Write-Host " SESSIONS  ($($sessions.Count) total)" -ForegroundColor Cyan
Write-Host (" " + ("-" * ($width - 1))) -ForegroundColor DarkGray
Write-Header $layout $width
Write-Host (" " + ("-" * ($width - 1))) -ForegroundColor DarkGray

for ($i = 0; $i -lt $sessions.Count; $i++) {
    $row = Get-RowData $sessions[$i] $i $layout
    Write-RowContent $row $layout ($i -eq $selected) $width
    Write-Host ""
}

Write-Host (" " + ("-" * ($width - 1))) -ForegroundColor DarkGray
Write-Host " Up/Down: navigate  Enter: select  D: delete  Esc: cancel" -ForegroundColor DarkGray
$msgLine = [Console]::CursorTop

# Compute positions from the bottom up (handles buffer scrolling)
$startLine = $msgLine - 2 - $sessions.Count
$headerTop = [Math]::Max(0, $startLine - 4)

[Console]::CursorVisible = $false

try {
    while ($true) {
        $key = [Console]::ReadKey($true)

        switch ($key.Key) {
            'UpArrow' {
                if ($selected -gt 0) {
                    $old = $selected; $selected--
                    Update-Row $sessions $old      $false $startLine $layout $width
                    Update-Row $sessions $selected $true  $startLine $layout $width
                }
            }
            'DownArrow' {
                if ($selected -lt $sessions.Count - 1) {
                    $old = $selected; $selected++
                    Update-Row $sessions $old      $false $startLine $layout $width
                    Update-Row $sessions $selected $true  $startLine $layout $width
                }
            }
            'Escape' {
                [Console]::CursorVisible = $true
                [Console]::SetCursorPosition(0, $msgLine)
                Write-Host ""
                exit 1
            }
            'Enter' {
                [Console]::CursorVisible = $true
                [Console]::SetCursorPosition(0, $msgLine)
                if ($env:CLAUDE_PICK_RESULT) {
                    Set-Content $env:CLAUDE_PICK_RESULT $sessions[$selected].UUID -NoNewline
                }
                Write-Output $sessions[$selected].UUID
                exit 0
            }
            'D' {
                [Console]::SetCursorPosition(0, $msgLine)
                $label = if ($sessions[$selected].Alias) { $sessions[$selected].Alias } else { $sessions[$selected].UUID.Substring(0,8) }
                Write-Host " Delete '$label'? [Y/n] ".PadRight($width) -ForegroundColor Yellow -NoNewline
                $dk = [Console]::ReadKey($true)
                [Console]::SetCursorPosition(0, $msgLine)
                Write-Host (" " * $width) -NoNewline

                if ($dk.Key -eq 'Enter' -or $dk.KeyChar -eq 'y' -or $dk.KeyChar -eq 'Y') {
                    $target = $sessions[$selected]
                    Remove-Item $target.Path -Force
                    $subDir = Join-Path $ProjectDir $target.UUID
                    if (Test-Path $subDir) { Remove-Item $subDir -Recurse -Force }
                    if ($target.Alias -and (Test-Path $aliasFile)) {
                        try {
                            $a = Get-Content $aliasFile -Raw | ConvertFrom-Json
                            if ($a.PSObject.Properties.Name -contains $target.Alias) {
                                $a.PSObject.Properties.Remove($target.Alias)
                                $a | ConvertTo-Json | Set-Content $aliasFile -Encoding UTF8
                                $uuidToAlias.Remove($target.UUID)
                            }
                        } catch {}
                    }

                    $sessions = Get-Sessions
                    if ($sessions.Count -eq 0) {
                        [Console]::CursorVisible = $true
                        [Console]::SetCursorPosition(0, $msgLine)
                        Write-Host "No sessions remaining." -ForegroundColor Red
                        exit 1
                    }
                    if ($selected -ge $sessions.Count) { $selected = $sessions.Count - 1 }
                    $layout = Get-Layout $sessions $width

                    # Redraw header area (4 lines: title, sep, columns, sep)
                    [Console]::SetCursorPosition(0, $headerTop)
                    Write-Host (" SESSIONS  ($($sessions.Count) total)").PadRight($width) -ForegroundColor Cyan
                    Write-Host (" " + ("-" * ($width - 1))) -ForegroundColor DarkGray
                    Write-Header $layout $width
                    Write-Host (" " + ("-" * ($width - 1))) -ForegroundColor DarkGray

                    for ($i = 0; $i -lt $sessions.Count; $i++) {
                        [Console]::SetCursorPosition(0, $startLine + $i)
                        $row = Get-RowData $sessions[$i] $i $layout
                        Write-RowContent $row $layout ($i -eq $selected) $width
                    }
                    # Clear old last row
                    [Console]::SetCursorPosition(0, $startLine + $sessions.Count)
                    Write-Host (" " * $width) -NoNewline

                    # Redraw footer
                    [Console]::SetCursorPosition(0, $startLine + $sessions.Count)
                    Write-Host (" " + ("-" * ($width - 1))) -ForegroundColor DarkGray
                    Write-Host " Up/Down: navigate  Enter: select  D: delete  Esc: cancel" -ForegroundColor DarkGray
                    $msgLine = [Console]::CursorTop
                }
            }
        }
    }
} finally {
    [Console]::CursorVisible = $true
}
