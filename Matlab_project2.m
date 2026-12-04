% P2M4 Matlab
% D.Chmura
% 11/2/26
% Vibration Level Detection

function Matlab_project2

clc; close all;

% Stop a game left running from an earlier run
oldTimers = timerfindall("Tag", "OlmCavernLoop");
if ~isempty(oldTimers)
    stop(oldTimers);
    delete(oldTimers(isvalid(oldTimers)));
end

%% Settings
PICO_PORT = "";
BAUD = 9600;
IDLE_TIMEOUT = 20;  % seconds until reset
NO_DATA_KICK = 3;   % seconds until soft reset
NO_DATA_DROP = 8;   % seconds until reconnect
ROUND_LOG = fullfile(fileparts(mfilename("fullpath")), "round_data.txt");
LEADERBOARD = fullfile(fileparts(mfilename("fullpath")), "leaderboard.txt");
SFX_DIR = fileparts(mfilename("fullpath"));
SFX_CAUGHT = fullfile(SFX_DIR, "Caught.mp3");                  % olm catches you
SFX_WIN = fullfile(SFX_DIR, "Ending like you won.mp3");        % reach the end
SFX_SPOT = fullfile(SFX_DIR, "Secret Path and Start.mp3");     % secret spot + round start
MUSIC_NAME = fullfile(fileparts(mfilename("fullpath")), "background_music"); % .mp3/.wav/.m4a/.ogg/.flac
MUSIC_VOLUME = 0.4; % 0-1
G = 9.81;           % 1g = shorted sensor
SHORT_TOL = 0.05;   % 1g tolerance
SHORT_WIN = 100;    % readings checked
SHORT_HITS = 10;    % 1g readings = shorting
LB_SHOW = 5;        % leaderboard places
B2B_GAP = 20;       % back to back gap (s)
NUM_EVENTS = 3;     % secret spots
SPOT_BONUS = 10;    % seconds off per spot
SMOOTH_N = 6;       % readings averaged
WARN_PCT = 70;      % warning at %
WARN_HOLD = 3;      % warning hold (s)
LEAVE_GRACE = 1;    % spot leave delay (s)
CHECK = char(10004);
CROSS = "X";

%% Error reporting
% Errors pop up in their own window and are saved to error_log.txt.
% last_step.txt records what the game was doing, so if MATLAB itself crashes
% the next launch shows the last step it reached.
ERROR_LOG = fullfile(fileparts(mfilename("fullpath")), "error_log.txt");
STEP_LOG = fullfile(fileparts(mfilename("fullpath")), "last_step.txt");
errFig = [];
errBox = [];
lastErrKey = "";
if isfile(STEP_LOG)
    lastStep = strjoin(readlines(STEP_LOG), newline);
    if ~startsWith(lastStep, "closed cleanly")
        showMsg("Last run did not close cleanly - MATLAB probably crashed", ...
            "Last step reached before the crash:" + newline + lastStep);
    end
end
crumb("started");

%% Colors
C.abyss = [0.02 0.09 0.17];
C.card  = [0.05 0.19 0.30];
C.aqua  = [0.30 0.95 0.90];
C.text  = [0.82 0.96 1.00];
C.glow  = [0.40 1.00 0.65];
C.coral = [1.00 0.42 0.45];
C.gold  = [1.00 0.80 0.35];
C.red   = [1.00 0.25 0.25];
C.blue  = [0.35 0.65 1.00];

%% Font
% Oh Whale (fonts/OhWhale-oYZq.ttf)
FONT = "Oh Whale";
if ispc && ~any(strcmp(listfonts, FONT))   % Windows-only install (Mac: double-click the .ttf in fonts/)
    fontSrc = fullfile(fileparts(mfilename("fullpath")), "fonts", "OhWhale-oYZq.ttf");
    fontDir = fullfile(getenv("LOCALAPPDATA"), "Microsoft", "Windows", "Fonts");
    if ~isfolder(fontDir), mkdir(fontDir); end
    fontDst = fullfile(fontDir, "OhWhale-oYZq.ttf");
    copyfile(fontSrc, fontDst);
    system("reg add ""HKCU\Software\Microsoft\Windows NT\CurrentVersion\Fonts"" " + ...
        "/v ""Oh Whale (TrueType)"" /t REG_SZ /d """ + fontDst + """ /f");
    warning("Installed the Oh Whale font - restart MATLAB if it doesn't show up.");
end

%% Main page window
% Use second monitor
mons = get(groot, "MonitorPositions");
if size(mons, 1) > 1
    mainPos = [mons(2,1)+60 mons(2,2)+60 900 620];
else
    mainPos = [520 120 900 620];
end

fig = uifigure("Name", "Olm Cavern", ...
    "Color", C.abyss, "Position", mainPos, ...
    "AutoResizeChildren", "off");

%% Admin page window
adminFig = uifigure("Name", "Olm Cavern - Admin", ...
    "Color", C.abyss, "Position", [40 60 1100 680], ...
    "AutoResizeChildren", "off");

aRoot = uigridlayout(adminFig, [6 2], ...
    "RowHeight", {40, '1x', 26, 46, 30, 4}, ...
    "ColumnWidth", {'1.7x', '1x'}, ...
    "Padding", [16 10 16 10], "RowSpacing", 6, "ColumnSpacing", 14, ...
    "BackgroundColor", C.abyss);

adminTtl = uilabel(aRoot, "Text", "ADMIN  -  Olm Cavern", ...
    "FontName", FONT, "FontSize", 24,"FontWeight", "bold", "FontColor", C.aqua);
adminTtl.Layout.Row = 1; adminTtl.Layout.Column = [1 2];

% Main page preview
previewPnl = uipanel(aRoot, "Title", "Main page preview", ...
    "BackgroundColor", C.abyss, "ForegroundColor", C.text, ...
    "FontWeight", "bold", "AutoResizeChildren", "off");
previewPnl.Layout.Row = 2; previewPnl.Layout.Column = 1;

% Sensor panel
sensPnl = uipanel(aRoot, "Title", "Sensors", ...
    "BackgroundColor", C.card, "ForegroundColor", C.text, "FontWeight", "bold");
sensPnl.Layout.Row = 2; sensPnl.Layout.Column = 2;
sg = uigridlayout(sensPnl, [12 2], ...
    "RowHeight", {28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 48, '1x'}, ...
    "ColumnWidth", {28, '1x'}, "Padding", 12, "RowSpacing", 6, ...
    "BackgroundColor", C.card);

% Beam lamps
startLamp = uilamp(sg, "Color", C.glow);
startLamp.Layout.Row = 1; startLamp.Layout.Column = 1;
startLbl = uilabel(sg, "Text", "Start Beam: clear", ...
    "FontSize", 16, "FontWeight", "bold", "FontColor", C.text);
startLbl.Layout.Row = 1; startLbl.Layout.Column = 2;

endLamp = uilamp(sg, "Color", C.glow);
endLamp.Layout.Row = 2; endLamp.Layout.Column = 1;
endLbl = uilabel(sg, "Text", "End Beam: clear", ...
    "FontSize", 16, "FontWeight", "bold", "FontColor", C.text);
endLbl.Layout.Row = 2; endLbl.Layout.Column = 2;

% Special event beam lamps (rows 3-5)
eventLamps = gobjects(1, NUM_EVENTS);
eventLbls  = gobjects(1, NUM_EVENTS);
eventHits  = zeros(1, NUM_EVENTS);   % times each event fired this session
for e = 1:NUM_EVENTS
    eventLamps(e) = uilamp(sg, "Color", C.glow);
    eventLamps(e).Layout.Row = 2 + e; eventLamps(e).Layout.Column = 1;
    eventLbls(e) = uilabel(sg, "Text", sprintf("Event %d Beam: clear", e), ...
        "FontSize", 16, "FontWeight", "bold", "FontColor", C.text);
    eventLbls(e).Layout.Row = 2 + e; eventLbls(e).Layout.Column = 2;
end

% Start button
btnLbl = uilabel(sg, "Text", "Start Button: not pressed", ...
    "FontSize", 16, "FontWeight", "bold", "FontColor", C.text);
btnLbl.Layout.Row = 6; btnLbl.Layout.Column = [1 2];
btnPresses = 0;

% Readouts
vibLbl = uilabel(sg, "Text", "Accelerometer: --", ...
    "FontSize", 16, "FontWeight", "bold", "FontColor", C.text);
vibLbl.Layout.Row = 7; vibLbl.Layout.Column = [1 2];
stateLbl = uilabel(sg, "Text", "Game State: start", ...
    "FontSize", 16, "FontWeight", "bold", "FontColor", C.gold);
stateLbl.Layout.Row = 8; stateLbl.Layout.Column = [1 2];
idleLbl = uilabel(sg, "Text", "Idle: 0 s", ...
    "FontSize", 16, "FontWeight", "bold", "FontColor", C.text);
idleLbl.Layout.Row = 9; idleLbl.Layout.Column = [1 2];
servoLbl = uilabel(sg, "Text", "Servo: --", ...
    "FontSize", 16, "FontWeight", "bold", "FontColor", C.text);
servoLbl.Layout.Row = 10; servoLbl.Layout.Column = [1 2];

% Accelerometer wiring check (admin only) - stuck at 1g means shorted/disconnected
wireLamp = uilamp(sg, "Color", C.glow);
wireLamp.Layout.Row = 11; wireLamp.Layout.Column = 1;
wireLbl = uilabel(sg, "Text", "Accel wiring: waiting for data", ...
    "FontSize", 16, "FontWeight", "bold", "FontColor", C.text, "WordWrap", "on");
wireLbl.Layout.Row = 11; wireLbl.Layout.Column = 2;

% Sensitivity slider
sldLbl = uilabel(aRoot, "Text", "Adjust Accelerometer Sensitivity!", ...
    "FontSize", 16, "FontWeight", "bold", "FontColor", C.gold);
sldLbl.Layout.Row = 3; sldLbl.Layout.Column = [1 2];

sld = uislider(aRoot, "range");
sld.Layout.Row = 4; sld.Layout.Column = [1 2];
sld.Step = 0.1;
sld.Limits = [0 40];
sld.MajorTicks = 0:2:40;                         % a number every 2, all the way across
sld.MajorTickLabels = string(sld.MajorTicks);
sld.MinorTicks = 0:0.5:40;
sld.Value = [1 5];                               % starting sensitivity range
sld.FontColor = C.text;

% Status and fullscreen
statusLbl = uilabel(aRoot, "Text", "Searching for Pico...", ...
    "FontSize", 14, "FontWeight", "bold", "FontColor", C.gold);
statusLbl.Layout.Row = 5; statusLbl.Layout.Column = 1;

fsBtn = uibutton(aRoot, "Text", "Main page fullscreen (F11)", ...
    "FontWeight", "bold", "FontColor", C.abyss, "BackgroundColor", C.aqua);
fsBtn.Layout.Row = 5; fsBtn.Layout.Column = 2;

% Button/keys leave a request
fsBtn.ButtonPushedFcn = @(~, ~) set(fsBtn, "UserData", "f11");
fig.WindowKeyPressFcn = @(~, evt) set(fsBtn, "UserData", evt.Key);
adminFig.WindowKeyPressFcn = @(~, evt) set(fsBtn, "UserData", evt.Key);

%% Game page (built twice)
% 1 = main page, 2 = admin preview
parents = {fig, previewPnl};

% Overlay screens: start, win, lose, Pico lost
scrBg    = [0.02 0.16 0.24; 0.02 0.20 0.16; 0.22 0.04 0.09; 0.07 0.06 0.20];
scrTitle = ["Start", "Win", "Lose", "Pico lost"];
scrColor = [C.aqua; C.glow; C.coral; C.gold];
scrImg   = ["olm_start.png", "confused_olm.png", "alert_olm.png", "confused_olm.png"];
scrSub   = ["Press the start button to dive into the cavern", ...
            "You made it through the cave without waking the olm up!", ...
            "Too much vibrations - the olm woke up...", ...
            "Plug in or restart the Pico - it will reconnect automatically"];

% Special event pages - shown while a special beam (B4/B5/B6) is broken during a
% round, and gone the instant the part leaves it. Each spot takes SPOT_BONUS seconds
% off the round time (once per spot per round). Extra effects go in onSpecialEvent().
evBg    = [0.10 0.05 0.25; 0.02 0.18 0.22; 0.20 0.12 0.02];
evTitle = ["Secret Spot 1", "Secret Spot 2", "Secret Spot 3"];
evColor = [C.gold; C.aqua; C.glow];
evImg   = ["olm_drawing_4am.png", "confused_olm.png", "alert_olm.png"];
evSub   = [sprintf("Olms can go over 10 years without eating!  -%d seconds off your time", SPOT_BONUS), ...
           sprintf("Olms are sociable creatures despite not being able to see.  -%d seconds off your time", SPOT_BONUS), ...
           sprintf("A group of olms is called a congress.  -%d seconds off your time", SPOT_BONUS)];

scrBg    = [scrBg; evBg];
scrTitle = [scrTitle evTitle];
scrColor = [scrColor; evColor];
scrImg   = [scrImg evImg];
scrSub   = [scrSub evSub];
NUM_SCR  = numel(scrTitle);    % 4 base screens + special events (screen 4 + e = event e)

gauges  = gobjects(2, 1);
titles  = gobjects(2, 1);
screens = gobjects(2, NUM_SCR);
bigLbls = gobjects(2, NUM_SCR);
subLbls = gobjects(2, NUM_SCR);
hints   = gobjects(2, NUM_SCR);
lbLbls  = gobjects(2, 1);   % leaderboard on the win screen
spotsLbls = gobjects(2, 1); % big secret spot marks on the win screen
instrLbls = gobjects(2, 1); % how-to-play instructions on the gameplay page
dialLbls  = gobjects(2, 1); % what the gauge means
warnLbls  = gobjects(2, 1); % "the olm feels your vibrations" warning

for k = 1:2
    grid = uigridlayout(parents{k}, [5 4], ...
        "RowHeight", {'0.02x', '0.12x', '1x', '0.12x', '0.02x'}, ...
        "ColumnWidth", {'0.02x', '1.3x', '1x', '0.02x'}, ...
        "Padding", 0, "RowSpacing", 6, "ColumnSpacing", 12, ...
        "BackgroundColor", C.abyss);

    titles(k) = uilabel(grid, "Text", "OLM CAVERN  -  Vibration Detection", ...
        "FontName", FONT, "FontSize", 28, "FontWeight", "bold", "FontColor", C.aqua);
    titles(k).Layout.Row = 2; titles(k).Layout.Column = [2 3];

    % Drawn by me fr
    img = uiimage(grid, "ImageSource", "olm_image.png");
    img.Layout.Row = 3; img.Layout.Column = 2;

    % Vibration gauge, with a label saying what it is and a warning underneath
    gaugeCol = uigridlayout(grid, [3 1], "RowHeight", {'0.3x', '1x', '0.3x'}, ...
        "ColumnWidth", {'1x'}, "Padding", 0, "RowSpacing", 4, "BackgroundColor", C.abyss);
    gaugeCol.Layout.Row = 3; gaugeCol.Layout.Column = 3;

    dialLbls(k) = uilabel(gaugeCol, "Text", sprintf("OLM ALERT METER\n100%% = olm wakes up"), ...
        "FontName", FONT, "FontSize", 18, "FontWeight", "bold", "FontColor", C.gold, ...
        "HorizontalAlignment", "center", "VerticalAlignment", "bottom", "WordWrap", "on");
    dialLbls(k).Layout.Row = 1;

    gauges(k) = uigauge(gaugeCol, ...
        "BackgroundColor", C.card, "FontColor", C.text, ...
        "ScaleColors", [C.glow; C.gold; C.coral], ...
        "ScaleColorLimits", [0 60; 60 80; 80 100]);
    gauges(k).Layout.Row = 2;

    warnLbls(k) = uilabel(gaugeCol, "Text", "The olm feels your vibrations!", ...
        "FontName", FONT, "FontSize", 18, "FontWeight", "bold", "FontColor", C.coral, ...
        "HorizontalAlignment", "center", "VerticalAlignment", "top", "WordWrap", "on", ...
        "Visible", "off");
    warnLbls(k).Layout.Row = 3;

    % Short reminder (full instructions are on the start page)
    instrLbls(k) = uilabel(grid, "Text", "Move gently & find the secret spots!", ...
        "FontName", FONT, "FontSize", 18, "FontWeight", "bold", "FontColor", C.text, ...
        "HorizontalAlignment", "center", "WordWrap", "on");
    instrLbls(k).Layout.Row = 4; instrLbls(k).Layout.Column = [2 3];

    % Full-page overlays
    for s = 1:NUM_SCR
        % Only the start page shows at launch (the last panel made would be on top)
        pnl = uipanel(grid, "BorderType", "none", "BackgroundColor", scrBg(s,:), ...
            "Visible", s == 1);
        pnl.Layout.Row = [1 5]; pnl.Layout.Column = [1 4];

        % Olm picture, title, subtitle, hint/instructions
        if s == 1
            rows = {'0.08x', '0.75x', '0.4x', '0.22x', '0.85x', '0.04x'};   % room for instructions
        elseif s == 2
            rows = {'0.03x', '1.6x', '0.5x', '0.4x', '0.22x', '0.03x'};     % room for leaderboard
        else
            rows = {'0.2x', '1.1x', '0.5x', '0.3x', '0.25x', '0.06x'};
        end
        ttlRow = 3;
        gl = uigridlayout(pnl, [numel(rows) 1], "RowHeight", rows, ...
            "ColumnWidth", {'1x'}, "Padding", 0, "RowSpacing", 0, ...
            "BackgroundColor", scrBg(s,:));
        if s == 2
            % Win page: olm on the left, leaderboard on the right
            winRow = uigridlayout(gl, [1 2], "ColumnWidth", {'0.7x', '1.3x'}, ...
                "Padding", 0, "ColumnSpacing", 20, "BackgroundColor", scrBg(s,:));
            winRow.Layout.Row = 2;
            olm = uiimage(winRow, "ImageSource", scrImg(s), "ScaleMethod", "fit");
            olm.Layout.Column = 1;
            lbCol = uigridlayout(winRow, [2 1], "RowHeight", {'0.4x', '1x'}, ...
                "Padding", 0, "RowSpacing", 2, "BackgroundColor", scrBg(s,:));
            lbCol.Layout.Column = 2;
            spotsLbls(k) = uilabel(lbCol, "Text", "", "Interpreter", "html", ...
                "FontName", FONT, "FontSize", 30, "FontColor", C.text, ...
                "HorizontalAlignment", "left", "VerticalAlignment", "bottom");
            spotsLbls(k).Layout.Row = 1;
            lbLbls(k) = uilabel(lbCol, "Text", "", "Interpreter", "html", ...
                "FontName", FONT, "FontSize", 22, "FontColor", C.text, ...
                "HorizontalAlignment", "left", "VerticalAlignment", "top");
            lbLbls(k).Layout.Row = 2;
        else
            olm = uiimage(gl, "ImageSource", scrImg(s), "ScaleMethod", "fit");
            olm.Layout.Row = 2;
        end

        bigLbls(k,s) = uilabel(gl, "Text", scrTitle(s), "FontName", FONT, "FontSize", 80, ...
            "FontWeight", "bold", "FontColor", scrColor(s,:), ...
            "HorizontalAlignment", "center", "VerticalAlignment", "bottom");
        bigLbls(k,s).Layout.Row = ttlRow;
        subLbls(k,s) = uilabel(gl, "Text", scrSub(s), "FontName", FONT, "FontSize", 22, ...
            "FontWeight", "bold", "FontColor", C.text, "HorizontalAlignment", "center", "WordWrap", "on");
        subLbls(k,s).Layout.Row = ttlRow + 1;
        hints(k,s) = uilabel(gl, "Text", "Move to start", "FontName", FONT, "FontSize", 24, ...
            "FontWeight", "bold", "FontColor", C.gold, "HorizontalAlignment", "center", ...
            "VerticalAlignment", "top", "WordWrap", "on");
        hints(k,s).Layout.Row = ttlRow + 2;

        screens(k,s) = pnl;
    end
    hints(k,4).Text = "Searching...";

    % Start page: how to play
    set(hints(k,1), "FontColor", C.text, "Text", sprintf( ...
        "HOW TO PLAY\n" + ...
        "Sneak the prey past the olm to the end of the cave\n" + ...
        "Move gently - shaking wakes the olm (watch the alert meter)\n" + ...
        "Find the 3 secret spots - each one takes %d s off your time\n" + ...
        "Fastest times make the leaderboard!", SPOT_BONUS));
end

lastHeights = [0 0];

%% Game state
gameState = "start";    % start/playing/win/lose
startBeamOn = false;
lastActivity = tic;
servoSent = -1;         % -1 = not sent
servoConfirmed = -1;    % -1 = unknown
lastServoSend = tic;
activeEvent = 0;        % 0 = none
spotsFound = false(1, NUM_EVENTS);
warnOn = false;
lastWarn = tic;
eventLeaving = false;
leaveTimer = tic;

vibes = 0.0;
vibPct = 0.0;           % 0-100
history = zeros(1, SMOOTH_N);

vibrationThreshold = 1.0;
vibrationMax = 5.0;

% Round stats
roundTimer = tic;
roundSum = 0;
roundCount = 0;
roundPeak = 0;

% Leaderboard
board = loadBoard();

% Short detection
stuckHist = false(1, SHORT_WIN);
shorting = false;

% AUDIO DISABLED FOR NOW (was crashing on Mac) - uncomment these and the
% playSfx / musicPlayer lines below to turn sound back on
% Sound effects
% sfxCaught = makeSfx(SFX_CAUGHT);
% sfxWin = makeSfx(SFX_WIN);
% sfxSpot = makeSfx(SFX_SPOT);

% Background music (none until a background_music file is added)
% musicPlayer = makeMusicPlayer();

% Back to back
lastRoundEnd = lastLoggedEnd();
backToBack = false;

%% Connection state
PicoObj = [];
picoPort = PICO_PORT;
pinned = PICO_PORT ~= "";
lastData = tic;
lastRetry = tic;
lastPortCheck = tic;
kicked = false;
firstTry = true;
readErrs = 0;       % NumBytesAvailable errors in a row

%% Game loop
% Runs on a timer so MATLAB stays free between ticks
% (a while loop keeps MATLAB busy and VS Code shuts it down)
gameTimer = timer("Tag", "OlmCavernLoop", ...
    "ExecutionMode", "fixedSpacing", "Period", 0.05, ...
    "BusyMode", "drop", ...
    "TimerFcn", @(~, ~) safeTick(), ...
    "StopFcn", @(~, ~) stopGame());
closing = false;

% Closing either window stops the game
fig.CloseRequestFcn = @(~, ~) stopGame();
adminFig.CloseRequestFcn = @(~, ~) stopGame();

start(gameTimer);
    %% One tick of the game
    function safeTick()
        try
            gameTick();
        catch tickErr
            % Keep the game running if something unexpected goes wrong
            showError("Game tick error", tickErr);
        end
    end

    %% Error window: shows the full error report (newest on top) and logs it
    function showError(where, err)
        try
            report = string(err.getReport("extended", "hyperlinks", "off"));
        catch
            report = string(err.message);
        end
        showMsg(where, report);
    end

    function showMsg(where, txt)
        % The same error every tick only gets shown/logged once
        key = where + txt;
        if key == lastErrKey
            return
        end
        lastErrKey = key;
        stamp = string(datetime("now", "Format", "yyyy-MM-dd HH:mm:ss"));
        full = stamp + "  -  " + where + newline + txt;
        fprintf(2, "%s\n", full);
        try
            fid = fopen(ERROR_LOG, "a");
            if fid >= 0
                fprintf(fid, "%s\n\n", full);
                fclose(fid);
            end
        catch
        end
        try
            if isempty(errFig) || ~isvalid(errFig)
                errFig = uifigure("Name", "Olm Cavern - ERROR", "Position", [120 120 760 420]);
                g = uigridlayout(errFig, [1 1]);
                errBox = uitextarea(g, "Editable", "off", "FontSize", 14, ...
                    "FontName", "Courier New", "Value", "");
            end
            errBox.Value = [splitlines(full); "----------"; string(errBox.Value)];
            figure(errFig);     % bring to front
        catch
        end
    end

    %% Breadcrumb: what the game is doing right now (survives a MATLAB crash)
    function crumb(step)
        try
            fid = fopen(STEP_LOG, "w");
            if fid >= 0
                fprintf(fid, "%s\n%s\n", step, string(datetime("now", "Format", "yyyy-MM-dd HH:mm:ss")));
                fclose(fid);
            end
        catch
        end
    end

    function gameTick()
        if ~isvalid(fig) || ~isvalid(adminFig)
            stopGame();
            return
        end

        % Fullscreen request
        key = "";
        if ~isempty(fsBtn.UserData)
            key = string(fsBtn.UserData);
            fsBtn.UserData = [];
        end
        if key == "f11" || (key == "escape" && fig.WindowState == "fullscreen")
            crumb("fullscreen button: switching from " + fig.WindowState);
            if fig.WindowState == "fullscreen"
                fig.WindowState = "normal";
                fsBtn.Text = "Main page fullscreen (F11)";
            else
                fig.WindowState = "fullscreen";
                fsBtn.Text = "Exit main fullscreen (Esc)";
            end
        end

        % Text scales with size
        heights = [fig.Position(4) previewPnl.Position(4)];
        for n = 1:2
            if heights(n) ~= lastHeights(n)
                h = heights(n);
                set(bigLbls(n,:), "FontSize", max(16, round(h * 0.15)));
                set([subLbls(n,:) hints(n,2:end)], "FontSize", max(10, round(h * 0.05)));
                hints(n,1).FontSize = max(9, round(h * 0.047));        % start page instructions
                lbLbls(n).FontSize = max(9, round(h * 0.036));
                spotsLbls(n).FontSize = max(12, round(h * 0.06));
                titles(n).FontSize = max(12, round(h * 0.055));
                instrLbls(n).FontSize = max(10, round(h * 0.05));
                set([dialLbls(n) warnLbls(n)], "FontSize", max(9, round(h * 0.04)));
                gauges(n).FontSize = max(8, round(h * 0.028));
            end
        end
        lastHeights = heights;

        % Show screen for state
        set(screens(:,1), "Visible", gameState == "start");
        set(screens(:,2), "Visible", gameState == "win");
        set(screens(:,3), "Visible", gameState == "lose");
        set(screens(:,4), "Visible", isempty(PicoObj));

        % Start screen title says "Move to start" until the prey is on the start beam
        % "Bring to start" text is red until the prey is on the start beam, then blue
        if startBeamOn
            set(bigLbls(:,1), "Text", "Start");
            set(subLbls(:,1), "Text", "Press the start button to dive into the cavern", "FontColor", C.blue);
            set(hints(:,2:3), "Text", "Press the start button to play again", "FontColor", C.blue);
        else
            set(bigLbls(:,1), "Text", "Move to start");
            set(subLbls(:,1), "Text", "Move the prey to the start line", "FontColor", C.red);
            set(hints(:,2:3), "Text", "Bring the prey back to the start to reset", "FontColor", C.red);
        end

        % Keep the background music looping (AUDIO DISABLED)
        % if ~isempty(musicPlayer) && ~isplaying(musicPlayer)
        %     play(musicPlayer);
        % end

        % "The olm feels your vibrations" - stays WARN_HOLD seconds after the meter drops
        if warnOn && (gameState ~= "playing" || toc(lastWarn) > WARN_HOLD)
            warnOn = false;
        end
        set(warnLbls, "Visible", warnOn);

        % Special event pages stay up only while the part is on that spot's beam
        % (they're cleared the moment the beam reports clear, or if the round ended)
        if activeEvent > 0 && (gameState ~= "playing" || ...
                (eventLeaving && toc(leaveTimer) > LEAVE_GRACE))
            activeEvent = 0;
            eventLeaving = false;
        end
        for ev = 1:NUM_EVENTS
            set(screens(:,4+ev), "Visible", activeEvent == ev);
        end

        % Admin readouts
        stateLbl.Text = "Game State: " + gameState;
        if gameState == "playing"
            stateLbl.Text = stateLbl.Text + sprintf(" (spots %d/%d)", nnz(spotsFound), NUM_EVENTS);
        end
        if activeEvent > 0
            stateLbl.Text = stateLbl.Text + sprintf(" - on spot %d", activeEvent);
            if eventLeaving
                stateLbl.Text = stateLbl.Text + " (leaving)";
            end
        end
        if gameState == "win" || gameState == "lose"
            idleLbl.Text = sprintf("Idle: %.0f s (resets at %d s)", toc(lastActivity), IDLE_TIMEOUT);
        else
            idleLbl.Text = "Idle: -- (only on win/lose)";
        end

        % Not connected
        if isempty(PicoObj)
            if firstTry || toc(lastRetry) > 1
                firstTry = false;
                lastRetry = tic;

                % Pick a port (USB serial only - Bluetooth COM ports hang when opened)
                [ports, usbPorts] = listPorts();
                tryPort = "";
                if any(ports == picoPort)
                    tryPort = picoPort;
                elseif ~pinned && ~isempty(usbPorts)
                    tryPort = usbPorts(end);
                end

                % Try opening it
                if tryPort ~= ""
                    try
                        PicoObj = serialport(tryPort, BAUD, "Timeout", 0.5);
                        configureTerminator(PicoObj, "LF");
                        flush(PicoObj);
                    catch
                        PicoObj = [];   % still booting
                    end
                end

                if ~isempty(PicoObj)
                    picoPort = tryPort;
                    lastData = tic;
                    lastPortCheck = tic;
                    kicked = false;
                    servoSent = -1;     % resend servo position to the new connection
                    servoConfirmed = -1;
                    set(screens(:,4), "Visible", "off");
                    set(statusLbl, "Text", "Pico connected on " + picoPort, "FontColor", C.glow);
                    fprintf("Connected to Pico on %s\n", picoPort);
                else
                    set(hints(:,4), "Text", "Searching... (" + ...
                        string(datetime("now", "Format", "HH:mm:ss")) + ")");
                    set(statusLbl, "Text", "Searching for Pico...", "FontColor", C.gold);
                end
            end
            drawnow;
            return
        end

        % Connected
        try
            vibrationThreshold = sld.Value(1);
            vibrationMax = sld.Value(2);

            % Read all messages
            % (NumBytesAvailable can throw a one-off error on Mac - skip that tick
            % instead of dropping the connection; only give up if it keeps failing)
            while bytesWaiting() > 0
                PicoMsg = readline(PicoObj);
                if isempty(PicoMsg)
                    break   % partial line
                end
                PicoMsg = strtrim(PicoMsg);
                if PicoMsg == ""
                    continue
                end
                lastData = tic;
                if kicked
                    kicked = false;
                    set(statusLbl, "Text", "Pico connected on " + picoPort, "FontColor", C.glow);
                end

                if startsWith(PicoMsg, 'S1:')
                    % Accelerometer
                    vibes = sscanf(PicoMsg, 'S1:%f');
                    if ~isscalar(vibes) || ~isfinite(vibes)
                        continue
                    end
                    if vibes < vibrationThreshold
                        vibPct = 0;
                    elseif vibes > vibrationMax
                        vibPct = 100;
                    else
                        vibPct = (((vibes - vibrationThreshold) / (vibrationMax - vibrationThreshold)) * 100.0);
                    end

                    history = [history(2:end) vibPct];
                    gaugeVal = mean(history);
                    set(gauges, "Value", gaugeVal);
                    vibLbl.Text = sprintf("Accelerometer: %.2f", vibes);
                    checkShort(vibes);

                    % Round stats
                    if gameState == "playing"
                        roundSum = roundSum + vibes;
                        roundCount = roundCount + 1;
                        roundPeak = max(roundPeak, vibes);
                        if gaugeVal >= WARN_PCT
                            warnOn = true;
                            lastWarn = tic;
                        end
                    end

                    % Too much vibration
                    if gameState == "playing" && gaugeVal >= 100
                        gameState = "lose";
                        lastActivity = tic;   % start idle countdown on lose screen
                        % playSfx(sfxCaught);   % AUDIO DISABLED
                        logRound("lose");
                    end

                elseif startsWith(PicoMsg, 'B1:')
                    % Start button
                    crumb("button: received (state " + gameState + ")");
                    btnPresses = btnPresses + 1;
                    btnLbl.Text = sprintf("Start Button: pressed (%d)", btnPresses);
                    lastActivity = tic;

                    if gameState == "start" && startBeamOn
                        gameState = "playing";
                        crumb("button: playing start sound");
                        % playSfx(sfxSpot);   % AUDIO DISABLED
                        crumb("button: start sound done, starting round");
                        history = zeros(1, SMOOTH_N);
                        roundTimer = tic;
                        % Back to back: started less than B2B_GAP s after the last round ended
                        downTime = seconds(datetime("now") - lastRoundEnd);
                        backToBack = ~isnan(downTime) && downTime < B2B_GAP;
                        if ~isnan(downTime)
                            fprintf("Round started %.1f s after the last one%s\n", downTime, ...
                                string(repmat(' (back to back)', 1, backToBack)));
                        end
                        roundSum = 0;
                        roundCount = 0;
                        roundPeak = 0;
                        spotsFound = false(1, NUM_EVENTS);
                        activeEvent = 0;
                        eventLeaving = false;
                        warnOn = false;
                        crumb("button: round started (then drawing the screen)");
                    elseif gameState == "win" || gameState == "lose"
                        gameState = "start";
                    end

                elseif startsWith(PicoMsg, 'B2:')
                    % Start beam
                    beamVal = sscanf(PicoMsg, 'B2:%d');
                    if ~isscalar(beamVal)
                        continue    % garbled message
                    end
                    wasOnStart = startBeamOn;
                    startBeamOn = beamVal == 1;
                    if startBeamOn
                        startLamp.Color = C.coral;
                        startLbl.Text = "Start Beam: part on";
                        % Prey brought back to the start after a round - reset to the start screen
                        if ~wasOnStart && (gameState == "win" || gameState == "lose")
                            gameState = "start";
                            lastActivity = tic;
                        end
                    else
                        startLamp.Color = C.glow;
                        startLbl.Text = "Start Beam: clear";
                    end

                elseif startsWith(PicoMsg, 'B3:')
                    % End beam
                    beamVal = sscanf(PicoMsg, 'B3:%d');
                    if ~isscalar(beamVal)
                        continue    % garbled message
                    end
                    if beamVal == 1
                        endLamp.Color = C.coral;
                        endLbl.Text = "End Beam: part on";
                        if gameState == "playing"
                            gameState = "win";
                            % playSfx(sfxWin);   % AUDIO DISABLED
                            lastActivity = tic;   % start idle countdown on win screen
                            logRound("win");
                            addWinner(toc(roundTimer));
                            activeEvent = 0;
                        end
                    else
                        endLamp.Color = C.glow;
                        endLbl.Text = "End Beam: clear";
                    end

                elseif startsWith(PicoMsg, ["B4:", "B5:", "B6:"])
                    % Special event beams (B4 = event 1, B5 = event 2, B6 = event 3)
                    vals = sscanf(PicoMsg, 'B%d:%d');
                    if numel(vals) ~= 2
                        continue    % garbled message
                    end
                    evNum = vals(1) - 3;
                    if vals(2) == 1
                        eventLamps(evNum).Color = C.coral;
                        eventLbls(evNum).Text = sprintf("Event %d Beam: part on", evNum);
                        if activeEvent == evNum
                            eventLeaving = false;   % beam flickered - still on the spot
                        elseif gameState == "playing" && ~spotsFound(evNum)
                            startSpecialEvent(evNum);   % each spot only counts once per round
                        end
                    else
                        eventLamps(evNum).Color = C.glow;
                        eventLbls(evNum).Text = sprintf("Event %d Beam: clear", evNum);
                        if activeEvent == evNum && ~eventLeaving
                            eventLeaving = true;    % back to the cave if it stays clear for LEAVE_GRACE
                            leaveTimer = tic;
                        end
                    end

                elseif startsWith(PicoMsg, 'V1:')
                    % Servo moved (Pico confirms the angle it set)
                    angleVal = sscanf(PicoMsg, 'V1:%d');
                    if isscalar(angleVal)
                        servoConfirmed = angleVal;
                        servoLbl.Text = sprintf("Servo: %d%s  (Pico confirmed %s)", angleVal, char(176), ...
                            string(datetime("now", "Format", "HH:mm:ss")));
                        fprintf("Servo confirmed at %d deg\n", angleVal);
                    end

                elseif startsWith(PicoMsg, 'E1:')
                    % Sensor error
                    set(statusLbl, "Text", "Pico: " + extractAfter(PicoMsg, 3), "FontColor", C.coral);

                else
                    fprintf("[Pico] %s\n", PicoMsg);
                end
            end

            % Pico went quiet
            if ~kicked && toc(lastData) > NO_DATA_KICK
                kicked = true;
                fprintf("Pico went quiet - sending soft reset\n");
                set(statusLbl, "Text", "Pico went quiet - restarting it...", "FontColor", C.gold);
                write(PicoObj, uint8([3 3 4]), "uint8");
            end
            if toc(lastData) > NO_DATA_DROP
                error("Pico:silent", "No data from the Pico for %d seconds", NO_DATA_DROP);
            end

            % Port unplugged
            if toc(lastPortCheck) > 1
                lastPortCheck = tic;
                if ~any(listPorts() == picoPort)
                    error("Pico:gone", "%s disappeared", picoPort);
                end
            end

            % Servo: 180 on the lose screen, back to 0 on the home screen
            if gameState == "lose"
                servoAngle = 180;
            elseif gameState == "start"
                servoAngle = 0;
            else
                servoAngle = servoSent;     % keep where it is
            end
            % Send on change, and keep resending once a second until the Pico confirms
            % (covers commands lost while the Pico was booting or after a soft reset)
            if servoAngle >= 0 && (servoAngle ~= servoSent || ...
                    (servoConfirmed ~= servoAngle && toc(lastServoSend) > 1))
                writeline(PicoObj, sprintf('s%d', servoAngle));
                lastServoSend = tic;
                if servoAngle ~= servoSent
                    fprintf("Servo -> %d deg\n", servoAngle);
                end
                servoSent = servoAngle;
                if servoConfirmed ~= servoAngle
                    servoLbl.Text = sprintf("Servo: sent %d%s, waiting for Pico...", servoAngle, char(176));
                end
            end

        catch err
            % Lost the Pico
            if ~isvalid(fig) || ~isvalid(adminFig)
                stopGame();
                return
            end
            fprintf("Lost connection: %s\n", err.message);
            % Real disconnects are expected; anything else is a bug - show it
            if ~startsWith(err.identifier, "Pico:")
                showError("Game loop error (game was reset to start)", err);
            end
            try
                delete(PicoObj);
            catch
            end
            PicoObj = [];
            lastRetry = tic;

            % Reset everything
            vibPct = 0;
            history = zeros(1, SMOOTH_N);
            set(gauges, "Value", 0);
            vibLbl.Text = "Accelerometer: --";
            stuckHist = false(1, SHORT_WIN);
            shorting = false;
            wireLamp.Color = C.glow;
            set(wireLbl, "Text", "Accel wiring: waiting for data", "FontColor", C.text);
            servoLbl.Text = "Servo: --";
            if gameState == "playing"
                logRound("disconnected");
            end
            gameState = "start";
            set(hints(:,4), "Text", "Searching...");
            set(statusLbl, "Text", "Pico lost - searching...", "FontColor", C.coral);
            return
        end

        % Idle reset
        if (gameState == "win" || gameState == "lose") && toc(lastActivity) > IDLE_TIMEOUT
            gameState = "start";
            history = zeros(1, SMOOTH_N);
        end

        drawnow;
    end

    %% Bytes waiting from the Pico
    % A one-off NumBytesAvailable error counts as "nothing yet" so the game keeps
    % going; only ~1 s of errors in a row is treated as a lost connection.
    function n = bytesWaiting()
        try
            n = PicoObj.NumBytesAvailable;
            readErrs = 0;
        catch readErr
            n = 0;
            readErrs = readErrs + 1;
            if readErrs == 1
                fprintf("Serial read hiccup (%s) - retrying\n", readErr.message);
            end
            if readErrs >= 20
                rethrow(readErr);
            end
        end
    end

    %% Serial ports: all COM ports, and just the USB ones (the Pico)
    % Reads the registry instead of serialportlist("available"), which takes ~5 s
    % per call probing Bluetooth ports and froze the game loop.
    function [ports, usbPorts] = listPorts()
        ports = strings(1, 0);
        usbPorts = strings(1, 0);
        if ~ispc
            ports = serialportlist("all");
            % Mac: the Pico is /dev/cu.usbmodem* (skip the /dev/tty.* twin and
            % Bluetooth ports - tty.* blocks/acts up when opened by serialport)
            usbPorts = ports(startsWith(ports, "/dev/cu.usbmodem"));
            return
        end
        key = 'HARDWARE\DEVICEMAP\SERIALCOMM';
        try
            devs = winqueryreg("name", "HKEY_LOCAL_MACHINE", key);
        catch
            return      % no serial ports at all
        end
        for i = 1:numel(devs)
            port = string(winqueryreg("HKEY_LOCAL_MACHINE", key, devs{i}));
            ports(end+1) = port; %#ok<AGROW>
            if ~contains(devs{i}, "Bth", "IgnoreCase", true)
                usbPorts(end+1) = port; %#ok<AGROW>
            end
        end
    end

    %% Stop the game and close both windows right away
    function stopGame()
        if closing
            return
        end
        closing = true;
        try
            if isvalid(gameTimer)
                stop(gameTimer);
            end
        catch
        end
        shutdown();
    end

    %% Leaderboard: read leaderboard.txt (name,time_s,date_time,spots,back_to_back)
    % time_s already has the secret spot bonus taken off; spots is e.g. "101"
    % (spot 1 and 3 found); back_to_back is 1 if the run started less than B2B_GAP
    % seconds after the previous round ended. Older lines missing columns still load.
    function b = loadBoard()
        b = struct("name", {}, "time", {}, "date", {}, "spots", {}, "b2b", {});
        if ~isfile(LEADERBOARD)
            return
        end
        try
            lines = readlines(LEADERBOARD);
            for i = 1:numel(lines)
                parts = split(strtrim(lines(i)), ",");
                t = str2double(parts(min(2, end)));
                if numel(parts) < 3 || isnan(t)
                    continue    % header, blank or broken line
                end
                spots = "";
                if numel(parts) >= 4
                    spots = parts(4);
                end
                b2b = numel(parts) >= 5 && parts(5) == "1";
                b(end+1) = struct("name", parts(1), "time", t, "date", parts(3), ...
                    "spots", spots, "b2b", b2b); %#ok<AGROW>
            end
            [~, order] = sort([b.time]);
            b = b(order);
        catch lbErr
            fprintf("Could not read leaderboard: %s\n", lbErr.message);
        end
    end

    %% Leaderboard: random unused name like "Sneaky Gecko 42"
    function name = makeName()
        adjs  = ["Sneaky", "Silent", "Quiet", "Tiptoe", "Shadow", "Stealthy", "Gentle", ...
                 "Hushed", "Misty", "Velvet", "Sleepy", "Soft-Step", "Careful", "Ghostly", ...
                 "Sly", "Nimble", "Feathery", "Whispering", "Murky", "Dusky", "Shy", ...
                 "Cunning", "Slippery", "Tranquil", "Drowsy", "Patient", "Graceful", "Mossy", ...
                 "Glowing", "Damp", "Echoing", "Hidden", "Lurking", "Crafty", "Wary", ...
                 "Featherfoot", "Muffled", "Twilight", "Murmuring", "Delicate", "Steady", "Calm"];
        nouns = ["Olm", "Gecko", "Newt", "Bat", "Shrimp", "Crayfish", "Salamander", ...
                 "Glowworm", "Cavefish", "Spelunker", "Pebble", "Axolotl", "Beetle", "Mole", ...
                 "Stalactite", "Stalagmite", "Cricket", "Spider", "Millipede", "Centipede", "Snail", ...
                 "Moth", "Toad", "Frog", "Isopod", "Worm", "Crystal", "Geode", ...
                 "Mushroom", "Lantern", "Explorer", "Miner", "Diver", "Ripple", "Puddle", ...
                 "Owl", "Fox", "Ferret", "Hedgehog", "Bubble", "Echo", "Pixie"];
        taken = string({board.name});
        for tries = 1:200
            name = adjs(randi(numel(adjs))) + " " + nouns(randi(numel(nouns))) + " " + randi(99);
            if ~any(taken == name)
                return
            end
        end
        name = name + " " + string(numel(board) + 1);   % very unlikely fallback
    end

    %% Leaderboard: add a winner, save, and show it on the win screen
    function addWinner(rawTime)
        bonus = SPOT_BONUS * nnz(spotsFound);
        t = max(0, rawTime - bonus);
        name = makeName();
        board(end+1) = struct("name", name, "time", t, ...
            "date", string(datetime("now", "Format", "yyyy-MM-dd HH:mm:ss")), ...
            "spots", string(char('0' + spotsFound)), "b2b", backToBack);
        [~, order] = sort([board.time]);
        board = board(order);
        pos = find(string({board.name}) == name, 1);

        % Save the whole board, fastest first
        try
            fid = fopen(LEADERBOARD, "w");
            if fid < 0
                error("could not open %s", LEADERBOARD);
            end
            closeFid = onCleanup(@() fclose(fid));
            fprintf(fid, "name,time_s,date_time,spots,back_to_back\n");
            for i = 1:numel(board)
                fprintf(fid, "%s,%.2f,%s,%s,%d\n", board(i).name, board(i).time, board(i).date, ...
                    board(i).spots, board(i).b2b);
            end
            clear closeFid
        catch lbErr
            fprintf("Could not save leaderboard: %s\n", lbErr.message);
        end

        % Win screen text
        if bonus > 0
            timeTxt = sprintf("%.1f s  -  %.1f s raw, -%d s bonus", t, rawTime, bonus);
        else
            timeTxt = sprintf("%.1f s", t);
        end
        set(subLbls(:,2), "Text", sprintf("You are %s  -  #%d of %d  (%s)", ...
            name, pos, numel(board), timeTxt));
        set(lbLbls, "Text", boardHtml(pos));
        set(spotsLbls, "Text", spotsHtml(pos));
        fprintf("Leaderboard: %s placed #%d of %d with %.2f s (%.2f raw, spots %s%s)\n", ...
            name, pos, numel(board), t, rawTime, board(pos).spots, ...
            string(repmat(', back to back', 1, backToBack)));
    end

    %% Three marks: green check = found, red X = missed
    % (MATLAB labels only support <font color>, not <span style>)
    function html = checksHtml(spots)
        html = "";
        spots = char(spots);
        if numel(spots) ~= NUM_EVENTS
            spots = repmat('0', 1, NUM_EVENTS);  % old entry - all X
        end
        for i = 1:NUM_EVENTS
            if spots(i) == '1'
                html = html + fontHtml("#33FF66", CHECK) + "&nbsp;";
            else
                html = html + fontHtml("#FF1F1F", CROSS) + "&nbsp;";
            end
        end
    end

    function h = fontHtml(col, txt)
        h = "<font color=""" + col + """>" + txt + "</font>";
    end

    function h = hexColor(c)
        h = sprintf("#%02X%02X%02X", round(c * 255));
    end

    %% Win screen: this round's secret spots (big label above the leaderboard)
    function html = spotsHtml(pos)
        found = nnz(char(board(pos).spots) == '1');
        html = "<b>" + fontHtml(hexColor(C.gold), "SECRET SPOTS") + ...
            fontHtml(hexColor(C.text), sprintf("&nbsp;&nbsp;%d of %d found", found, NUM_EVENTS)) + ...
            "<br>" + checksHtml(board(pos).spots) + "</b>";
    end

    %% Leaderboard: top places as HTML, with the new player highlighted
    function html = boardHtml(pos)
        hex = @hexColor;
        rows = 1:min(LB_SHOW, numel(board));
        if pos > LB_SHOW
            rows = [rows 0 pos];    % 0 = "..." gap, then the player's own place
        end
        html = "<b>" + fontHtml(hex(C.gold), "LEADERBOARD") + "</b><br>";
        anyB2B = false;
        for r = rows
            if r == 0
                html = html + fontHtml(hex(C.text), "...") + "<br>";
                continue
            end
            line = sprintf("#%d&nbsp;&nbsp;%s&nbsp;&nbsp;-&nbsp;&nbsp;%.1f s&nbsp;&nbsp;", r, board(r).name, board(r).time);
            checks = checksHtml(board(r).spots);
            if board(r).b2b
                checks = checks + fontHtml(hex(C.gold), "&nbsp;B2B");
                anyB2B = true;
            end
            if r == pos
                html = html + "<b>" + fontHtml(hex(C.glow), line) + checks + ...
                    fontHtml(hex(C.glow), "&nbsp;&lt;- you") + "</b><br>";
            else
                html = html + fontHtml(hex(C.text), line) + checks + "<br>";
            end
        end
        if anyB2B
            html = html + fontHtml(hex(C.gold), sprintf("B2B = back to back (under %d s after the last round)", B2B_GAP));
        end
    end

    %% Special events: show the event page and run its effect
    % Only called the first time a spot is found each round
    function startSpecialEvent(n)
        % playSfx(sfxSpot);   % AUDIO DISABLED
        activeEvent = n;
        eventLeaving = false;
        spotsFound(n) = true;
        eventHits(n) = eventHits(n) + 1;
        set(hints(:,4+n), "Text", sprintf("Spots found: %d of %d  -  leave the spot to go back to the cave", ...
            nnz(spotsFound), NUM_EVENTS));
        fprintf("Special event %d triggered (%.1f s into the round, %d total)\n", ...
            n, toc(roundTimer), eventHits(n));
        onSpecialEvent(n);
    end

    %% Special events: put any extra effect for each spot here
    % Runs the first time the spot's beam is broken each round (the SPOT_BONUS time bonus is
    % already handled above). The page text/image lives in the "Special event pages"
    % section near the top. Examples of things
    % you can change from here: roundTimer, vibrationThreshold/vibrationMax (sld.Value),
    % history (the gauge), gameState, or send the Pico a command with writeline(PicoObj, ...).
    function onSpecialEvent(n)
        switch n
            case 1
                % TODO: special event 1 effect
            case 2
                % TODO: special event 2 effect
            case 3
                % TODO: special event 3 effect
        end
    end

    %% Append one round to round_data.txt
    function logRound(result)
        try
            info = dir(ROUND_LOG);
            newFile = isempty(info) || info.bytes == 0;
            fid = fopen(ROUND_LOG, "a");
            if fid < 0
                error("could not open %s", ROUND_LOG);
            end
            closeFid = onCleanup(@() fclose(fid));
            if newFile
                fprintf(fid, "date_time,result,time_s,threshold_low,threshold_high,avg_accel,peak_accel,samples\n");
            end
            avgAccel = roundSum / max(roundCount, 1);
            fprintf(fid, "%s,%s,%.2f,%.1f,%.1f,%.3f,%.3f,%d\n", ...
                string(datetime("now", "Format", "yyyy-MM-dd HH:mm:ss")), result, toc(roundTimer), ...
                vibrationThreshold, vibrationMax, avgAccel, roundPeak, roundCount);
            fprintf("Round logged: %s in %.1f s (avg %.2f, peak %.2f)\n", ...
                result, toc(roundTimer), avgAccel, roundPeak);
        catch logErr
            fprintf("Could not log round: %s\n", logErr.message);
        end
        lastRoundEnd = datetime("now");     % for spotting back-to-back runs
    end

    %% Accelerometer short check (admin screen only)
    % A shorted or disconnected ADXL345 reads x = y = z = 0, and the Pico's formula
    % turns that into exactly 1g. Normal readings are ~0 at rest, so lots of readings
    % sitting at 1g means the wiring is shorting.
    function checkShort(v)
        stuckHist = [stuckHist(2:end) abs(v - G) < SHORT_TOL];
        hits = nnz(stuckHist);
        wasShorting = shorting;
        shorting = hits >= SHORT_HITS;
        if shorting
            wireLamp.Color = C.coral;
            set(wireLbl, "Text", sprintf("Accel SHORTING? stuck at 1g (%d of last %d) - check wiring", ...
                hits, SHORT_WIN), "FontColor", C.coral);
            if ~wasShorting
                fprintf("Accelerometer looks shorted - %d of the last %d readings stuck at 1g\n", hits, SHORT_WIN);
            end
        else
            wireLamp.Color = C.glow;
            set(wireLbl, "Text", "Accel wiring: OK", "FontColor", C.text);
            if wasShorting
                fprintf("Accelerometer readings back to normal\n");
            end
        end
    end

    %% Sound effects
    function p = makeSfx(file)
        p = [];
        if ismac
            % audioplayer crashes MATLAB on macOS when played from the timer,
            % so on Mac just keep the file path and play it with afplay
            if isfile(file)
                p = string(file);
            else
                fprintf("Sound unavailable (%s): file not found\n", file);
            end
            return
        end
        try
            [y, fs] = audioread(file);
            p = audioplayer(y, fs);
        catch sndErr
            fprintf("Sound unavailable (%s): %s\n", file, sndErr.message);
        end
    end

    function playSfx(p)
        try
            if isempty(p)
                return
            end
            if isstring(p)
                % Mac: macOS's own player, in the background so the game doesn't wait
                system("killall afplay >/dev/null 2>&1; afplay """ + p + """ >/dev/null 2>&1 &");
            else
                stop(p);
                play(p);
            end
        catch sndErr
            showError("Could not play sound", sndErr);
        end
    end

    %% Background music: first background_music.* file found, looped by gameTick
    function p = makeMusicPlayer()
        p = [];
        for ext = [".mp3", ".wav", ".m4a", ".ogg", ".flac"]
            f = MUSIC_NAME + ext;
            if ~isfile(f)
                continue
            end
            try
                [y, fs] = audioread(f);
                p = audioplayer(single(y * MUSIC_VOLUME), fs);
                fprintf("Background music: %s\n", f);
            catch musErr
                fprintf("Could not load music %s: %s\n", f, musErr.message);
            end
            return
        end
        fprintf("No background music - add background_music.mp3 (or .wav) next to the game\n");
    end

    %% When the last round in round_data.txt ended (so back to back works across restarts)
    function t = lastLoggedEnd()
        t = NaT;
        try
            lines = readlines(ROUND_LOG, "EmptyLineRule", "skip");
            if numel(lines) > 1
                t = datetime(extractBefore(lines(end), ","), "InputFormat", "yyyy-MM-dd HH:mm:ss");
            end
        catch
        end
    end

    %% Cleanup
    function shutdown()
        % Windows first, so closing always works even if the cleanup below fails
        figs = [fig adminFig];
        delete(figs(isvalid(figs)));
        if gameState == "playing"
            logRound("quit");
            gameState = "start";
        end
        % AUDIO DISABLED
        % try
        %     if ~isempty(musicPlayer)
        %         stop(musicPlayer);
        %         musicPlayer = [];
        %     end
        % catch
        % end
        if ~isempty(PicoObj)
            try
                writeline(PicoObj, "a0");
            catch
            end
            try
                delete(PicoObj);
            catch
            end
        end
        PicoObj = [];
        if isvalid(gameTimer)
            delete(gameTimer);
        end
        crumb("closed cleanly");
        fprintf("Olm Cavern closed\n");
    end

end
