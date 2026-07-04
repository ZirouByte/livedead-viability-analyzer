function LiveDeadAnalysisApp
% LIVEDEADANALYSISAPP  Step-by-step GUI for batch Live/Dead viability analysis.
%
%   Left sidebar = numbered steps; right side = that step's content
%   (instructions, folder/upload, settings, and a live preview). Mirrors the
%   Block Analysis app layout.
%
%   Workflow:
%     Step 0  Instructions
%     Step 1  Select folders (and scan for images)
%     Step 2  Preprocessing & blur
%     Step 3  Thresholding
%     Step 4  Segmentation (fibroblast-aware) & area
%     Step 5  Run full analysis
%     Step 6  Results & QC
%
%   Just run:  LiveDeadAnalysisApp     (requires the Image Processing Toolbox)

%% ------------------------- THEME -------------------------------------
fontName = 'Times New Roman';
CLR.bg        = [0.98 0.96 0.97];
CLR.panel     = [1.00 1.00 1.00];
CLR.sidebar   = [0.96 0.92 0.94];
CLR.accent    = [0.78 0.27 0.45];   % rose-magenta
CLR.accentTxt = [1.00 1.00 1.00];
CLR.info      = [0.45 0.36 0.62];   % twilight purple
CLR.success   = [0.42 0.28 0.55];   % berry
CLR.header    = [0.30 0.18 0.32];
CLR.muted     = [0.45 0.40 0.45];
CLR.stepIdle  = [0.90 0.84 0.88];
CLR.stepIdleTx= [0.32 0.22 0.34];

stepTitles = {'Instructions', 'Select Folders', 'Preprocessing & Blur', ...
    'Thresholding', 'Segmentation & Area', 'Run Analysis', 'Results & Overlays'};

%% ------------------------- STATE -------------------------------------
S = struct();
S.currentStep    = 0;
S.foundPaths     = {};
S.foundNames     = {};
S.foundDays      = {};
S.previewIdx     = 0;
S.outputFolder   = '';
S.qcFolder       = '';
S.qcFiles        = {};
S.qcIndex        = 0;
S.resultsTable   = table();
S.summaryBySample= table();
S.summaryByGroup = table();
S.stepBtns       = gobjects(1,7);
S.panels         = gobjects(1,7);
S.previewDrops   = gobjects(1,0);
S.stepDone       = false(1,7);
S.prevImg2 = []; S.prevImg3 = []; S.prevImg4 = []; S.qcImgCurrent = [];
bRow = 0;   % shared row counter used while building each panel

%% ------------------------- FIGURE ------------------------------------
fig = uifigure('Name', 'Live/Dead Viability Analysis', ...
    'Color', CLR.bg, 'Position', [70 70 1220 780]);

outer = uigridlayout(fig, [2 2]);
outer.ColumnWidth = {250, '1x'};
outer.RowHeight   = {52, '1x'};
outer.Padding     = [10 10 10 10];
outer.ColumnSpacing = 10;
outer.RowSpacing  = 10;
outer.BackgroundColor = CLR.bg;

%% ------------------------- TOP BAR -----------------------------------
topBar = uipanel(outer, 'BackgroundColor', CLR.accent, 'BorderType', 'none');
topBar.Layout.Row = 1; topBar.Layout.Column = [1 2];
tbg = uigridlayout(topBar, [1 2]);
tbg.ColumnWidth = {'1x', 130};
tbg.Padding = [14 6 12 6];
tbg.BackgroundColor = CLR.accent;
topTitle = uilabel(tbg, 'Text', 'Live / Dead Viability Analysis', ...
    'FontName', fontName, 'FontSize', 19, 'FontWeight', 'bold', ...
    'FontColor', CLR.accentTxt, 'VerticalAlignment', 'center');
topTitle.Layout.Row = 1; topTitle.Layout.Column = 1;
startOverBtn = uibutton(tbg, 'Text', 'Start Over', 'FontName', fontName, ...
    'FontWeight', 'bold', 'BackgroundColor', [1 1 1], 'FontColor', CLR.accent, ...
    'ButtonPushedFcn', @onStartOver);
startOverBtn.Layout.Row = 1; startOverBtn.Layout.Column = 2;

%% ------------------------- SIDEBAR -----------------------------------
sidePanel = uipanel(outer, 'BackgroundColor', CLR.sidebar, 'BorderType', 'none');
sidePanel.Layout.Row = 2; sidePanel.Layout.Column = 1;
sg = uigridlayout(sidePanel, [9 1]);
sg.RowHeight = [{40}, repmat({46}, 1, 7), {'1x'}];
sg.Padding = [10 12 10 12];
sg.RowSpacing = 8;
sg.BackgroundColor = CLR.sidebar;

sideTitle = uilabel(sg, 'Text', 'Steps', 'FontName', fontName, ...
    'FontSize', 16, 'FontWeight', 'bold', 'FontColor', CLR.header, ...
    'HorizontalAlignment', 'center');
sideTitle.Layout.Row = 1; sideTitle.Layout.Column = 1;

for kStep = 0:6
    b = uibutton(sg, 'Text', sprintf('   %d   %s', kStep, stepTitles{kStep+1}), ...
        'FontName', fontName, 'FontSize', 13, ...
        'HorizontalAlignment', 'left', ...
        'BackgroundColor', CLR.stepIdle, 'FontColor', CLR.stepIdleTx, ...
        'ButtonPushedFcn', @(~,~) showStep(kStep));
    b.Layout.Row = kStep + 2; b.Layout.Column = 1;
    S.stepBtns(kStep+1) = b;
end

%% ------------------------- CONTENT AREA ------------------------------
contentPanel = uipanel(outer, 'BackgroundColor', CLR.panel, 'BorderType', 'none');
contentPanel.Layout.Row = 2; contentPanel.Layout.Column = 2;
cg = uigridlayout(contentPanel, [1 1]);
cg.Padding = [0 0 0 0];
cg.BackgroundColor = CLR.panel;

% Each step panel is placed in the same single cell and toggled via Visible.
for kStep = 0:6
    pnl = uipanel(cg, 'BorderType', 'none', 'BackgroundColor', CLR.panel, ...
        'Visible', 'off');
    pnl.Layout.Row = 1; pnl.Layout.Column = 1;
    S.panels(kStep+1) = pnl;
end

buildStep0(S.panels(1));
buildStep1(S.panels(2));
buildStep2(S.panels(3));
buildStep3(S.panels(4));
buildStep4(S.panels(5));
buildStep5(S.panels(6));
buildStep6(S.panels(7));

% Apply morphology preset defaults + auto enable/disable states, then show step 0.
onPresetChanged();
onAutoBlurToggle();
onAutoThreshToggle();
onAutoSegToggle();
showStep(0);

%% ===================================================================
%% ======================= NESTED: NAV ===============================
%% ===================================================================

    function showStep(k)
        S.currentStep = k;
        for ii = 0:6
            S.panels(ii+1).Visible = matlab.lang.OnOffSwitchState(ii == k);
        end
        if k == 0
            S.stepDone(1) = true;   % reading the instructions counts as done
        end
        refreshSidebar();
        % Auto-refresh previews / summaries when entering certain steps.
        switch k
            case {2, 3, 4}
                runPreview(k);
            case 5
                refreshRunSummary();
        end
    end

    function refreshSidebar()
        for ii = 0:6
            base = sprintf('   %d   %s', ii, stepTitles{ii+1});
            if S.stepDone(ii+1)
                b = S.stepBtns(ii+1);
                b.Text = [base '    ' char(10003)];   % check mark on the right
            else
                b = S.stepBtns(ii+1);
                b.Text = base;
            end
            if ii == S.currentStep
                b.BackgroundColor = CLR.accent; b.FontColor = CLR.accentTxt;
            else
                b.BackgroundColor = CLR.stepIdle; b.FontColor = CLR.stepIdleTx;
            end
        end
    end

    function markStepDone(k)
        S.stepDone(k+1) = true;
        refreshSidebar();
    end

    function onStartOver(~, ~)
        sel = uiconfirm(fig, ['Start over? This clears the loaded folder, results, ' ...
            'and progress, and resets all settings to defaults.'], 'Start Over', ...
            'Options', {'Start Over', 'Cancel'}, 'DefaultOption', 2, 'CancelOption', 2);
        if ~strcmp(sel, 'Start Over'), return; end
        resetSession();
    end

    function resetSession()
        % Data / progress
        S.foundPaths = {}; S.foundNames = {}; S.foundDays = {}; S.previewIdx = 0;
        S.outputFolder = ''; S.qcFolder = ''; S.qcFiles = {}; S.qcIndex = 0;
        S.resultsTable = table(); S.summaryBySample = table(); S.summaryByGroup = table();
        S.stepDone = false(1,7);
        S.prevImg2 = []; S.prevImg3 = []; S.prevImg4 = []; S.qcImgCurrent = [];

        % Inputs
        S.folderField.Value = '';
        S.dayField.Value = 'Day 1, Day 2, Day 3';
        S.extField.Value = '*.tif, *.tiff, *.jpg, *.jpeg, *.png';
        S.saveQCBox.Value = true;
        S.scanStatus.Text = 'No scan yet.';

        % Auto boxes
        S.autoBlurBox.Value = true; S.autoThreshBox.Value = true; S.autoSegBox.Value = true;

        % Blur / preprocessing
        S.deblurMode.Value = 'Auto (if blurry)';
        S.blurThresh.Value = 5; S.sharpenRadius.Value = 2; S.sharpenAmount.Value = 1.2;
        S.gaussSigma.Value = 0.6; S.bgDisk.Value = 50;

        % Thresholding
        S.adaptiveBox.Value = true; S.sensLive.Value = 0.48; S.sensDead.Value = 0.45;
        S.bgCutoff.Value = 0.08;

        % Segmentation
        S.morphPreset.Value = 'Elongated (fibroblast)';
        S.minLive.Value = 40; S.minDead.Value = 30;
        S.maxAreaField.Value = 'Inf'; S.minSolidity.Value = 0; S.borderBox.Value = true;
        onPresetChanged();   % sets watershed/protect/closing for the preset

        % Clear tables, previews, overlays, area graph
        S.allTable.Data = table(); S.sampleTable.Data = table(); S.groupTable.Data = table();
        S.resultsInfo.Text = 'No results yet. Run the analysis in Step 5.';
        S.areaSummary.Text = 'Run the analysis to compute area shares.';
        S.qcDrop.Items = {'(no overlay images yet)'};
        S.logArea.Value = {'Log will appear here when you run the analysis.'};
        S.runStatus.Text = 'Ready.'; S.runSummary.Text = '';
        for a = {S.prevAxes2, S.prevAxes3, S.prevAxes4, S.qcAxes}
            cla(a{1}); title(a{1}, ''); axis(a{1}, 'off');
        end
        cla(S.areaAxes); title(S.areaAxes, 'Live-cell area share across days');
        legend(S.areaAxes, 'off');
        S.prevStats2.Text = 'Scan folders in Step 1, then Update preview.';
        S.prevStats3.Text = 'Scan folders in Step 1, then Update preview.';
        S.prevStats4.Text = 'Scan folders in Step 1, then Update preview.';
        updatePreviewDrops();

        % Re-apply enable states and return to step 0
        onAutoBlurToggle(); onAutoThreshToggle(); onAutoSegToggle();
        showStep(0);
    end

%% ===================================================================
%% ==================== NESTED: PANEL BUILDERS =======================
%% ===================================================================

    function gd = stepGrid(parent, headerText)
        % Standard step layout: a header row, then a content sub-grid.
        og = uigridlayout(parent, [2 1]);
        og.RowHeight = {44, '1x'};
        og.Padding = [16 14 16 14];
        og.RowSpacing = 8;
        og.BackgroundColor = CLR.panel;
        h = uilabel(og, 'Text', headerText, 'FontName', fontName, ...
            'FontSize', 19, 'FontWeight', 'bold', 'FontColor', CLR.accent);
        h.Layout.Row = 1; h.Layout.Column = 1;
        gd = uigridlayout(og, [1 1]);   % caller replaces with real grid
        gd.Layout.Row = 2; gd.Layout.Column = 1;
        gd.Padding = [0 0 0 0];
        gd.BackgroundColor = CLR.panel;
    end

    % ---- small control builders (operate on a given grid, auto-row) ----
    function r = bnext(), bRow = bRow + 1; r = bRow; end

    function mkHeaderIn(gd, txt)
        r = bnext();
        h = uilabel(gd, 'Text', txt, 'FontName', fontName, 'FontWeight', 'bold', ...
            'FontSize', 14, 'FontColor', CLR.header);
        h.Layout.Row = r; h.Layout.Column = [1 2];
    end

    function h = mkTextIn(gd, labelTxt, val)
        r = bnext();
        l = uilabel(gd, 'Text', labelTxt, 'FontName', fontName, 'HorizontalAlignment', 'right');
        l.Layout.Row = r; l.Layout.Column = 1;
        h = uieditfield(gd, 'text', 'Value', val, 'FontName', fontName);
        h.Layout.Row = r; h.Layout.Column = 2;
    end

    function h = mkNumIn(gd, labelTxt, val, lo, hi)
        r = bnext();
        l = uilabel(gd, 'Text', labelTxt, 'FontName', fontName, 'HorizontalAlignment', 'right');
        l.Layout.Row = r; l.Layout.Column = 1;
        h = uieditfield(gd, 'numeric', 'Value', val, 'Limits', [lo hi], 'FontName', fontName);
        h.Layout.Row = r; h.Layout.Column = 2;
    end

    function h = mkSpinIn(gd, labelTxt, val, lo, hi, stp)
        r = bnext();
        l = uilabel(gd, 'Text', labelTxt, 'FontName', fontName, 'HorizontalAlignment', 'right');
        l.Layout.Row = r; l.Layout.Column = 1;
        h = uispinner(gd, 'Value', val, 'Limits', [lo hi], 'Step', stp, 'FontName', fontName);
        h.Layout.Row = r; h.Layout.Column = 2;
    end

    function h = mkDropIn(gd, labelTxt, items, val)
        r = bnext();
        l = uilabel(gd, 'Text', labelTxt, 'FontName', fontName, 'HorizontalAlignment', 'right');
        l.Layout.Row = r; l.Layout.Column = 1;
        h = uidropdown(gd, 'Items', items, 'Value', val, 'FontName', fontName);
        h.Layout.Row = r; h.Layout.Column = 2;
    end

    function h = mkCheckIn(gd, labelTxt, val)
        r = bnext();
        h = uicheckbox(gd, 'Text', labelTxt, 'Value', val, 'FontName', fontName);
        h.Layout.Row = r; h.Layout.Column = [1 2];
    end

    function h = mkNoteIn(gd, txt)
        r = bnext();
        h = uilabel(gd, 'Text', txt, 'FontName', fontName, 'FontSize', 11, ...
            'FontAngle', 'italic', 'FontColor', CLR.muted, 'WordWrap', 'on');
        h.Layout.Row = r; h.Layout.Column = [1 2];
    end

    function b = mkBtnIn(gd, txt, cb, col, bg)
        r = bnext();
        b = uibutton(gd, 'Text', txt, 'FontName', fontName, 'FontWeight', 'bold', ...
            'BackgroundColor', bg, 'FontColor', [1 1 1], 'ButtonPushedFcn', cb);
        b.Layout.Row = r; b.Layout.Column = col;
    end

    function mkNav(gd, stepIdx)
        r = bnext();
        if stepIdx > 0
            bb = uibutton(gd, 'Text', '< Back', 'FontName', fontName, ...
                'ButtonPushedFcn', @(~,~) showStep(stepIdx-1));
            bb.Layout.Row = r; bb.Layout.Column = 1;
        end
        if stepIdx < 6
            nb = uibutton(gd, 'Text', 'Next >', 'FontName', fontName, ...
                'FontWeight', 'bold', 'BackgroundColor', CLR.info, 'FontColor', [1 1 1], ...
                'ButtonPushedFcn', @(~,~) showStep(stepIdx+1));
            nb.Layout.Row = r; nb.Layout.Column = 2;
        end
    end

    % ===================== STEP 0: INSTRUCTIONS =====================
    function buildStep0(parent)
        gd = stepGrid(parent, '0   Instructions');
        gd.RowHeight = {'1x', 'fit'};
        gd.ColumnWidth = {'1x'};
        html = uihtml(gd);
        html.Layout.Row = 1; html.Layout.Column = 1;
        html.HTMLSource = instructionsHTML();
        navg = uigridlayout(gd, [1 2]);
        navg.Layout.Row = 2; navg.Layout.Column = 1;
        navg.ColumnWidth = {'1x', 120};
        navg.Padding = [0 0 0 0];
        navg.BackgroundColor = CLR.panel;
        sp = uilabel(navg, 'Text', ''); sp.Layout.Row = 1; sp.Layout.Column = 1;
        nb = uibutton(navg, 'Text', 'Start  >', 'FontName', fontName, 'FontWeight', 'bold', ...
            'BackgroundColor', CLR.accent, 'FontColor', [1 1 1], ...
            'ButtonPushedFcn', @(~,~) showStep(1));
        nb.Layout.Row = 1; nb.Layout.Column = 2;
    end

    % ===================== STEP 1: SELECT FOLDERS ===================
    function buildStep1(parent)
        gd = stepGrid(parent, '1   Select Folders');
        bRow = 0;
        inner = uigridlayout(gd, [20 2]);
        inner.RowHeight = repmat({'fit'}, 1, 20);
        inner.ColumnWidth = {180, '1x'};
        inner.RowSpacing = 7; inner.Padding = [0 0 0 0];
        inner.BackgroundColor = CLR.panel;

        mkHeaderIn(inner, 'Image source');
        S.folderField = mkTextIn(inner, 'Main folder', '');
        mkBtnIn(inner, 'Browse...', @onBrowse, 2, CLR.info);
        S.dayField = mkTextIn(inner, 'Day folders', 'Day 1, Day 2, Day 3');
        S.extField = mkTextIn(inner, 'Extensions', '*.tif, *.tiff, *.jpg, *.jpeg, *.png');

        mkHeaderIn(inner, 'Output options');
        S.saveQCBox = mkCheckIn(inner, 'Save labeled overlay images (for the Overlay Check tab)', true);

        mkHeaderIn(inner, 'Scan');
        mkBtnIn(inner, 'Scan folders for images', @(~,~) scanFolders(), [1 2], CLR.accent);
        rr = bnext();
        S.scanStatus = uilabel(inner, 'Text', 'No scan yet.', 'FontName', fontName, ...
            'FontColor', CLR.muted, 'WordWrap', 'on');
        S.scanStatus.Layout.Row = rr; S.scanStatus.Layout.Column = [1 2];

        mkNav(inner, 1);
    end

    % ===================== STEP 2: BLUR =============================
    function buildStep2(parent)
        gd = stepGrid(parent, '2   Preprocessing & Blur');
        twocol = uigridlayout(gd, [1 2]);
        twocol.ColumnWidth = {'1.1x', '1x'};
        twocol.Padding = [0 0 0 0]; twocol.ColumnSpacing = 14;
        twocol.BackgroundColor = CLR.panel;

        bRow = 0;
        left = uigridlayout(twocol, [20 2]);
        left.Layout.Row = 1; left.Layout.Column = 1;
        left.RowHeight = repmat({'fit'}, 1, 20);
        left.ColumnWidth = {165, '1x'}; left.RowSpacing = 7; left.Padding = [0 0 0 0];
        left.BackgroundColor = CLR.panel;

        mkHeaderIn(left, 'Focus / deblur');
        S.autoBlurBox = mkCheckIn(left, 'Auto (set from each image)', true);
        S.autoBlurBox.ValueChangedFcn = @(~,~) onAutoBlurToggle();
        mkNoteIn(left, ['Auto reads each image''s sharpness and deblurs only the ' ...
            'soft ones, scaling the amount to how blurry it is (so it differs image ' ...
            'to image). Uncheck to set the deblur mode and sharpening by hand.']);
        S.deblurMode    = mkDropIn(left, 'Deblur mode', {'Off', 'Auto (if blurry)', 'Always'}, 'Auto (if blurry)');
        S.blurThresh    = mkNumIn(left, 'Blur threshold (focus)', 5, 0, Inf);
        S.sharpenRadius = mkNumIn(left, 'Sharpen radius', 2, 0.1, 50);
        S.sharpenAmount = mkNumIn(left, 'Sharpen amount', 1.2, 0, 10);
        mkHeaderIn(left, 'Smoothing / background');
        S.gaussSigma    = mkNumIn(left, 'Gaussian sigma', 0.6, 0, 10);
        S.bgDisk        = mkSpinIn(left, 'Background disk radius (> cell size)', 50, 1, 400, 1);
        mkBtnIn(left, 'Update preview', @(~,~) runPreview(2), [1 2], CLR.info);
        mkNav(left, 2);

        [S.prevAxes2, S.prevStats2] = buildPreviewPane(twocol);
    end

    % ===================== STEP 3: THRESHOLDING =====================
    function buildStep3(parent)
        gd = stepGrid(parent, '3   Thresholding');
        twocol = uigridlayout(gd, [1 2]);
        twocol.ColumnWidth = {'1.1x', '1x'};
        twocol.Padding = [0 0 0 0]; twocol.ColumnSpacing = 14;
        twocol.BackgroundColor = CLR.panel;

        bRow = 0;
        left = uigridlayout(twocol, [16 2]);
        left.Layout.Row = 1; left.Layout.Column = 1;
        left.RowHeight = repmat({'fit'}, 1, 16);
        left.ColumnWidth = {165, '1x'}; left.RowSpacing = 7; left.Padding = [0 0 0 0];
        left.BackgroundColor = CLR.panel;

        mkHeaderIn(left, 'Threshold settings');
        S.autoThreshBox = mkCheckIn(left, 'Auto (set from each image)', true);
        S.autoThreshBox.ValueChangedFcn = @(~,~) onAutoThreshToggle();
        mkNoteIn(left, ['Auto picks the live/dead cutoff from each image itself ' ...
            '(Otsu), so it adapts per image. Uncheck to use the fixed sensitivities below.']);
        S.adaptiveBox = mkCheckIn(left, 'Use adaptive threshold', true);
        S.sensLive    = mkNumIn(left, 'Live sensitivity (green)', 0.48, 0, 1);
        S.sensDead    = mkNumIn(left, 'Dead sensitivity (red)', 0.45, 0, 1);
        S.bgCutoff    = mkNumIn(left, 'Background cutoff', 0.08, 0, 1);
        mkBtnIn(left, 'Update preview', @(~,~) runPreview(3), [1 2], CLR.info);
        mkNav(left, 3);

        [S.prevAxes3, S.prevStats3] = buildPreviewPane(twocol);
    end

    % ===================== STEP 4: SEGMENTATION =====================
    function buildStep4(parent)
        gd = stepGrid(parent, '4   Segmentation & Area');
        twocol = uigridlayout(gd, [1 2]);
        twocol.ColumnWidth = {'1.1x', '1x'};
        twocol.Padding = [0 0 0 0]; twocol.ColumnSpacing = 14;
        twocol.BackgroundColor = CLR.panel;

        bRow = 0;
        left = uigridlayout(twocol, [26 2]);
        left.Layout.Row = 1; left.Layout.Column = 1;
        left.RowHeight = repmat({'fit'}, 1, 26);
        left.ColumnWidth = {175, '1x'}; left.RowSpacing = 6; left.Padding = [0 0 0 0];
        left.BackgroundColor = CLR.panel;

        mkHeaderIn(left, 'Splitting (fibroblast-aware)');
        S.autoSegBox = mkCheckIn(left, 'Auto (set from each image)', true);
        S.autoSegBox.ValueChangedFcn = @(~,~) onAutoSegToggle();
        mkNoteIn(left, ['Auto estimates typical cell size and shape from each image ' ...
            'and sets the min area and splitting (round vs. elongated) to match, per ' ...
            'image. Uncheck to set everything below by hand.']);
        S.morphPreset = mkDropIn(left, 'Cell morphology', ...
            {'Round', 'Elongated (fibroblast)', 'Custom'}, 'Elongated (fibroblast)');
        S.morphPreset.ValueChangedFcn = @onPresetChanged;
        S.useWatershed  = mkCheckIn(left, 'Use watershed splitting', true);
        S.watershedH    = mkNumIn(left, 'Split suppression (H)', 4, 0, 50);
        S.protectBox    = mkCheckIn(left, 'Protect elongated cells', true);
        S.elongThresh   = mkNumIn(left, 'Elongation threshold (ecc.)', 0.85, 0, 1);
        S.closingRadius = mkSpinIn(left, 'Closing radius (reconnect tails)', 2, 0, 50, 1);
        mkHeaderIn(left, 'Size / shape filters');
        S.minLive     = mkSpinIn(left, 'Min live area (px)', 40, 1, 100000, 1);
        S.minDead     = mkSpinIn(left, 'Min dead area (px)', 30, 1, 100000, 1);
        S.maxAreaField= mkTextIn(left, 'Max area (px, or Inf)', 'Inf');
        S.minSolidity = mkNumIn(left, 'Min solidity (0 = off)', 0, 0, 1);
        S.borderBox   = mkCheckIn(left, 'Exclude border objects (touching image edge)', true);
        mkBtnIn(left, 'Update preview', @(~,~) runPreview(4), [1 2], CLR.info);
        mkNav(left, 4);

        [S.prevAxes4, S.prevStats4] = buildPreviewPane(twocol);
    end

    % ===================== STEP 5: RUN ==============================
    function buildStep5(parent)
        gd = stepGrid(parent, '5   Run Analysis');
        col = uigridlayout(gd, [4 1]);
        col.RowHeight = {'fit', 60, 'fit', '1x'};
        col.Padding = [0 0 0 0]; col.RowSpacing = 10;
        col.BackgroundColor = CLR.panel;

        S.runSummary = uilabel(col, 'Text', '', 'FontName', fontName, ...
            'WordWrap', 'on', 'VerticalAlignment', 'top');
        S.runSummary.Layout.Row = 1; S.runSummary.Layout.Column = 1;

        runBtn = uibutton(col, 'Text', 'Run Full Analysis', 'FontName', fontName, ...
            'FontSize', 15, 'FontWeight', 'bold', 'BackgroundColor', CLR.accent, ...
            'FontColor', [1 1 1], 'ButtonPushedFcn', @onRun);
        runBtn.Layout.Row = 2; runBtn.Layout.Column = 1;

        S.runStatus = uilabel(col, 'Text', 'Ready.', 'FontName', fontName, ...
            'FontColor', CLR.muted, 'WordWrap', 'on');
        S.runStatus.Layout.Row = 3; S.runStatus.Layout.Column = 1;

        S.logArea = uitextarea(col, 'Editable', 'off', 'FontName', 'Consolas', ...
            'Value', {'Log will appear here when you run the analysis.'});
        S.logArea.Layout.Row = 4; S.logArea.Layout.Column = 1;
    end

    % ===================== STEP 6: RESULTS ==========================
    function buildStep6(parent)
        gd = stepGrid(parent, '6   Results & Overlay Check');
        col = uigridlayout(gd, [2 1]);
        col.RowHeight = {'fit', '1x'};
        col.Padding = [0 0 0 0]; col.RowSpacing = 8;
        col.BackgroundColor = CLR.panel;

        topg = uigridlayout(col, [1 2]);
        topg.Layout.Row = 1; topg.Layout.Column = 1;
        topg.ColumnWidth = {'1x', 200};
        topg.Padding = [0 0 0 0]; topg.BackgroundColor = CLR.panel;
        S.resultsInfo = uilabel(topg, 'Text', 'No results yet. Run the analysis in Step 5.', ...
            'FontName', fontName, 'FontColor', CLR.muted, 'WordWrap', 'on');
        S.resultsInfo.Layout.Row = 1; S.resultsInfo.Layout.Column = 1;
        openBtn = uibutton(topg, 'Text', 'Open output folder', 'FontName', fontName, ...
            'BackgroundColor', CLR.info, 'FontColor', [1 1 1], ...
            'ButtonPushedFcn', @onOpenOutput);
        openBtn.Layout.Row = 1; openBtn.Layout.Column = 2;

        tabs = uitabgroup(col);
        tabs.Layout.Row = 2; tabs.Layout.Column = 1;

        t1 = uitab(tabs, 'Title', 'All Results');
        g1 = uigridlayout(t1, [1 1]); g1.Padding = [6 6 6 6];
        S.allTable = uitable(g1, 'FontName', fontName);
        S.allTable.Layout.Row = 1; S.allTable.Layout.Column = 1;

        t2 = uitab(tabs, 'Title', 'Summary (by Sample)');
        g2 = uigridlayout(t2, [1 1]); g2.Padding = [6 6 6 6];
        S.sampleTable = uitable(g2, 'FontName', fontName);
        S.sampleTable.Layout.Row = 1; S.sampleTable.Layout.Column = 1;

        t3 = uitab(tabs, 'Title', 'Summary (by Group)');
        g3 = uigridlayout(t3, [1 1]); g3.Padding = [6 6 6 6];
        S.groupTable = uitable(g3, 'FontName', fontName);
        S.groupTable.Layout.Row = 1; S.groupTable.Layout.Column = 1;

        % --- Area % tab: live/dead share of total cell area + trend over days ---
        tA = uitab(tabs, 'Title', 'Area %');
        gA = uigridlayout(tA, [3 1]);
        gA.RowHeight = {'fit', 'fit', '1x'}; gA.Padding = [8 8 8 8]; gA.RowSpacing = 6;
        aNote = uilabel(gA, 'Text', ['Cell area is reported as a percentage of total ' ...
            'cell area (live + dead), since absolute area needs the microscope ' ...
            'magnification. The graph tracks the live-area share across days.'], ...
            'FontName', fontName, 'FontColor', CLR.muted, 'WordWrap', 'on');
        aNote.Layout.Row = 1; aNote.Layout.Column = 1;
        S.areaSummary = uilabel(gA, 'Text', 'Run the analysis to compute area shares.', ...
            'FontName', fontName, 'FontSize', 14, 'FontWeight', 'bold', ...
            'FontColor', CLR.header, 'WordWrap', 'on');
        S.areaSummary.Layout.Row = 2; S.areaSummary.Layout.Column = 1;
        S.areaAxes = uiaxes(gA);
        S.areaAxes.Layout.Row = 3; S.areaAxes.Layout.Column = 1;
        title(S.areaAxes, 'Live-cell area share across days');

        % --- Overlay Check tab (formerly "QC"): inspect the outlined images ---
        t4 = uitab(tabs, 'Title', 'Overlay Check');
        g4 = uigridlayout(t4, [3 3]);
        g4.RowHeight = {'fit', 'fit', '1x'}; g4.ColumnWidth = {'fit', '1x', 'fit'};
        g4.Padding = [6 6 6 6];
        ocNote = uilabel(g4, 'Text', ['Overlay Check shows each analyzed image with the ' ...
            'detected outlines (yellow = live, cyan = dead) so you can confirm the ' ...
            'algorithm segmented correctly. Click an image to enlarge it.'], ...
            'FontName', fontName, 'FontColor', CLR.muted, 'WordWrap', 'on');
        ocNote.Layout.Row = 1; ocNote.Layout.Column = [1 3];
        pv = uibutton(g4, 'Text', '< Prev', 'FontName', fontName, ...
            'ButtonPushedFcn', @(~,~) stepQC(-1));
        pv.Layout.Row = 2; pv.Layout.Column = 1;
        S.qcDrop = uidropdown(g4, 'Items', {'(no overlay images yet)'}, 'FontName', fontName, ...
            'ValueChangedFcn', @onQCDropChanged);
        S.qcDrop.Layout.Row = 2; S.qcDrop.Layout.Column = 2;
        nx = uibutton(g4, 'Text', 'Next >', 'FontName', fontName, ...
            'ButtonPushedFcn', @(~,~) stepQC(1));
        nx.Layout.Row = 2; nx.Layout.Column = 3;
        S.qcAxes = uiaxes(g4);
        S.qcAxes.Layout.Row = 3; S.qcAxes.Layout.Column = [1 3];
        title(S.qcAxes, 'Overlays appear here after a run (click image to enlarge)');
        axis(S.qcAxes, 'image'); axis(S.qcAxes, 'off');
    end

    function [ax, statsLbl] = buildPreviewPane(twocol)
        right = uigridlayout(twocol, [3 1]);
        right.Layout.Row = 1; right.Layout.Column = 2;
        right.RowHeight = {'fit', '1x', 'fit'};
        right.Padding = [0 0 0 0]; right.RowSpacing = 6;
        right.BackgroundColor = CLR.panel;

        pdrow = uigridlayout(right, [1 2]);
        pdrow.Layout.Row = 1; pdrow.Layout.Column = 1;
        pdrow.ColumnWidth = {120, '1x'}; pdrow.Padding = [0 0 0 0];
        pdrow.BackgroundColor = CLR.panel;
        pl = uilabel(pdrow, 'Text', 'Preview image', 'FontName', fontName, ...
            'HorizontalAlignment', 'right');
        pl.Layout.Row = 1; pl.Layout.Column = 1;
        pd = uidropdown(pdrow, 'Items', {'(scan in Step 1)'}, 'FontName', fontName, ...
            'ValueChangedFcn', @onPreviewPick);
        pd.Layout.Row = 1; pd.Layout.Column = 2;
        S.previewDrops(end+1) = pd; %#ok<AGROW>

        ax = uiaxes(right);
        ax.Layout.Row = 2; ax.Layout.Column = 1;
        title(ax, 'Preview (click image to enlarge)'); axis(ax, 'image'); axis(ax, 'off');

        statsLbl = uilabel(right, 'Text', 'Scan folders in Step 1, then Update preview.', ...
            'FontName', fontName, 'FontColor', CLR.muted, 'WordWrap', 'on');
        statsLbl.Layout.Row = 3; statsLbl.Layout.Column = 1;
    end

%% ===================================================================
%% ==================== NESTED: CALLBACKS ============================
%% ===================================================================

    function onBrowse(~, ~)
        startDir = S.folderField.Value;
        if isempty(startDir) || ~isfolder(startDir), startDir = pwd; end
        sel = uigetdir(startDir, 'Select the main folder containing the day folders');
        figure(fig);
        if isequal(sel, 0), return; end
        S.folderField.Value = sel;
    end

    function onPresetChanged(~, ~)
        if ~isfield(S, 'morphPreset') || ~isvalid(S.morphPreset), return; end
        switch S.morphPreset.Value
            case 'Round'
                S.useWatershed.Value  = true;
                S.watershedH.Value    = 1;
                S.protectBox.Value    = false;
                S.closingRadius.Value = 0;
            case 'Elongated (fibroblast)'
                S.useWatershed.Value  = true;
                S.watershedH.Value    = 4;
                S.protectBox.Value    = true;
                S.elongThresh.Value   = 0.85;
                S.closingRadius.Value = 2;
            otherwise
                % Custom: leave as-is.
        end
    end

    function setEnable(handles, on)
        state = 'off'; if on, state = 'on'; end
        for k = 1:numel(handles)
            h = handles{k};
            if ~isempty(h) && isvalid(h), h.Enable = state; end
        end
    end

    function onAutoBlurToggle(~, ~)
        if ~isfield(S, 'autoBlurBox') || ~isvalid(S.autoBlurBox), return; end
        manual = ~S.autoBlurBox.Value;
        setEnable({S.deblurMode, S.sharpenRadius, S.sharpenAmount}, manual);
        if ismember(S.currentStep, [2 3 4]), runPreview(S.currentStep); end
    end

    function onAutoThreshToggle(~, ~)
        if ~isfield(S, 'autoThreshBox') || ~isvalid(S.autoThreshBox), return; end
        manual = ~S.autoThreshBox.Value;
        setEnable({S.adaptiveBox, S.sensLive, S.sensDead}, manual);
        if ismember(S.currentStep, [2 3 4]), runPreview(S.currentStep); end
    end

    function onAutoSegToggle(~, ~)
        if ~isfield(S, 'autoSegBox') || ~isvalid(S.autoSegBox), return; end
        manual = ~S.autoSegBox.Value;
        setEnable({S.morphPreset, S.useWatershed, S.watershedH, S.protectBox, ...
            S.elongThresh, S.closingRadius, S.minLive, S.minDead}, manual);
        if ismember(S.currentStep, [2 3 4]), runPreview(S.currentStep); end
    end

    function scanFolders(~, ~)
        p = readBasicParams();
        if isempty(p.mainFolder) || ~isfolder(p.mainFolder)
            S.scanStatus.Text = 'Select a valid main folder first.';
            return;
        end
        S.foundPaths = {}; S.foundNames = {}; S.foundDays = {};
        perDay = '';
        for d = 1:numel(p.dayFolders)
            folder = fullfile(p.mainFolder, p.dayFolders{d});
            files = listImages(folder, p.extensions);
            perDay = sprintf('%s   %s: %d\n', perDay, p.dayFolders{d}, numel(files));
            for i = 1:numel(files)
                S.foundPaths{end+1} = fullfile(folder, files(i).name); %#ok<AGROW>
                S.foundNames{end+1} = sprintf('%s / %s', p.dayFolders{d}, files(i).name); %#ok<AGROW>
                S.foundDays{end+1}  = p.dayFolders{d}; %#ok<AGROW>
            end
        end
        nTot = numel(S.foundPaths);
        if nTot == 0
            S.scanStatus.Text = sprintf('No images found.\n%s', perDay);
        else
            S.previewIdx = 1;
            S.scanStatus.Text = sprintf('Found %d images.\n%s', nTot, perDay);
            markStepDone(1);
        end
        updatePreviewDrops();
    end

    function updatePreviewDrops(~, ~)
        if isempty(S.foundNames)
            items = {'(scan in Step 1)'};
        else
            items = S.foundNames;
        end
        for k = 1:numel(S.previewDrops)
            dd = S.previewDrops(k);
            if isvalid(dd)
                dd.Items = items;
                if ~isempty(S.foundNames)
                    dd.Value = items{min(max(S.previewIdx,1), numel(items))};
                end
            end
        end
    end

    function onPreviewPick(src, ~)
        idx = find(strcmp(S.foundNames, src.Value), 1);
        if ~isempty(idx)
            S.previewIdx = idx;
            % sync the other dropdowns
            for k = 1:numel(S.previewDrops)
                if isvalid(S.previewDrops(k)) && ~isempty(S.foundNames)
                    S.previewDrops(k).Value = S.foundNames{idx};
                end
            end
            if ismember(S.currentStep, [2 3 4])
                runPreview(S.currentStep);
            end
        end
    end

    function runPreview(stepNum)
        switch stepNum
            case 2, ax = S.prevAxes2; lbl = S.prevStats2;
            case 3, ax = S.prevAxes3; lbl = S.prevStats3;
            case 4, ax = S.prevAxes4; lbl = S.prevStats4;
            otherwise, return;
        end
        if isempty(S.foundPaths) || S.previewIdx < 1
            lbl.Text = 'Scan folders in Step 1 first.';
            return;
        end
        try
            p = getParams();
        catch ME
            lbl.Text = ['Settings error: ' ME.message];
            return;
        end

        path = S.foundPaths{S.previewIdx};
        I = imread(path);
        if ndims(I) == 3 && size(I,3) > 3, I = I(:,:,1:3); end
        if ndims(I) ~= 3 || size(I,3) < 3
            lbl.Text = 'Selected file is not an RGB image.';
            return;
        end
        I = im2double(I);
        greenChan = I(:,:,2); redChan = I(:,:,1);

        focusScore = computeFocusScore(greenChan);
        [pEff, info] = effectiveParams(greenChan, focusScore, p);

        if stepNum == 2
            showClickable(ax, I, 'Original image');
            blurTxt = 'sharp';
            if focusScore < p.blurThreshold, blurTxt = 'BLURRY'; end
            modeTxt = 'manual'; if p.autoBlur, modeTxt = 'auto'; end
            deblurTxt = 'no'; if info.deblurApplied, deblurTxt = 'yes'; end
            lbl.Text = sprintf(['Focus score: %.2f  (%s; threshold %.2f)  [%s]\n' ...
                'Deblur applied: %s   |   sharpen amount: %.2f'], ...
                focusScore, blurTxt, p.blurThreshold, modeTxt, deblurTxt, info.sharpenAmount);
            markStepDone(2);
            return;
        end

        segLive = makeSegParams(pEff, p.sensLive, pEff.minLive);
        segDead = makeSegParams(pEff, p.sensDead, pEff.minDead);
        BW_live = segmentCells(greenChan, segLive);
        BW_dead = segmentCells(redChan,   segDead);
        BW_dead(BW_live & BW_dead) = 0;

        % Step 3 draws thicker, distinct outlines to inspect each cell.
        thick = 0; if stepNum == 3, thick = 1; end
        qc = makeQCOverlay(I, BW_live, BW_dead, thick);
        showClickable(ax, qc, 'Segmentation: yellow = live, cyan = dead (click to enlarge)');

        CCl = bwconncomp(BW_live); CCd = bwconncomp(BW_dead);
        liveN = CCl.NumObjects; deadN = CCd.NumObjects; tot = liveN + deadN;
        liveA = sum(BW_live(:)); deadA = sum(BW_dead(:));
        totA = liveA + deadA;
        if tot > 0, viab = liveN/tot*100; else, viab = NaN; end
        if totA > 0, liveAreaPct = liveA/totA*100; else, liveAreaPct = NaN; end

        baseTxt = sprintf(['Live: %d   Dead: %d   Count viability: %.1f%%\n' ...
            'Live area: %d px   Dead area: %d px   Live area: %.1f%% of total cell area'], ...
            liveN, deadN, viab, liveA, deadA, liveAreaPct);

        if stepNum == 3
            lbl.Text = sprintf('%s\nThreshold: %s', baseTxt, info.thrMode);
        elseif stepNum == 4 && p.autoSeg && ~isnan(info.medEcc)
            lbl.Text = sprintf(['%s\nAuto: %s cells, median area %.0f px, ' ...
                'min area %d px'], baseTxt, info.morph, info.medArea, pEff.minLive);
        else
            lbl.Text = baseTxt;
        end
        markStepDone(stepNum);
    end

    function showClickable(ax, img, ttl)
        him = imshow(img, 'Parent', ax);
        title(ax, ttl, 'Interpreter', 'none');
        axis(ax, 'image'); axis(ax, 'off');
        try
            disableDefaultInteractivity(ax);
            ax.Toolbar.Visible = 'off';
        catch
        end
        him.ButtonDownFcn = @(~,~) enlargeImage(img, ttl);
        ax.ButtonDownFcn  = @(~,~) enlargeImage(img, ttl);
    end

    function enlargeImage(img, ttl)
        if isempty(img), return; end
        ef = uifigure('Name', 'Enlarged view', 'Color', [0.08 0.06 0.08]);
        eg = uigridlayout(ef, [1 1]); eg.Padding = [6 6 6 6];
        eg.BackgroundColor = [0.08 0.06 0.08];
        eax = uiaxes(eg); eax.Layout.Row = 1; eax.Layout.Column = 1;
        imshow(img, 'Parent', eax);
        title(eax, ttl, 'Interpreter', 'none', 'Color', [1 1 1]);
        axis(eax, 'image'); axis(eax, 'off');
    end

    function refreshRunSummary()
        p = readBasicParams();
        nImg = numel(S.foundPaths);
        if nImg == 0
            txt = 'No images scanned yet. Go back to Step 1 and click "Scan folders".';
        else
            txt = sprintf(['Ready to analyze %d images from: %s\n' ...
                'Day folders: %s\nSave overlay images: %s\n\n' ...
                'Click "Run Full Analysis" to process every image and write the CSV tables.'], ...
                nImg, p.mainFolder, strjoin(p.dayFolders, ', '), ...
                ternStr(S.saveQCBox.Value, 'yes', 'no'));
        end
        S.runSummary.Text = txt;
    end

    function onRun(~, ~)
        try
            p = getParams();
        catch ME
            uialert(fig, ME.message, 'Invalid settings'); return;
        end
        if isempty(p.mainFolder) || ~isfolder(p.mainFolder)
            uialert(fig, 'Select a valid main folder in Step 1.', 'No folder'); return;
        end
        if isempty(S.foundPaths)
            scanFolders();
        end
        if isempty(S.foundPaths)
            uialert(fig, 'No images found. Check Step 1.', 'No images'); return;
        end

        S.logArea.Value = {sprintf('Started: %s', char(datetime('now')))};
        S.outputFolder = fullfile(p.mainFolder, 'Analysis_Output');
        S.qcFolder = fullfile(S.outputFolder, 'Overlay_Images');
        if ~exist(S.outputFolder, 'dir'), mkdir(S.outputFolder); end
        if p.saveQC && ~exist(S.qcFolder, 'dir'), mkdir(S.qcFolder); end

        resultsCell = {};
        S.qcFiles = {};
        nTot = numel(S.foundPaths);

        dlg = uiprogressdlg(fig, 'Title', 'Analyzing', 'Message', 'Starting...', ...
            'Cancelable', 'on');
        cleanupDlg = onCleanup(@() closeIfValid(dlg)); %#ok<NASGU>

        for k = 1:nTot
            if dlg.CancelRequested
                appendLog('Canceled by user.'); S.runStatus.Text = 'Canceled.'; return;
            end
            path = S.foundPaths{k};
            [~, nm, ext] = fileparts(path);
            fileName = [nm ext];
            dlg.Value = k / nTot;
            dlg.Message = sprintf('(%d/%d) %s', k, nTot, fileName);

            try
                [rowData, qcName] = analyzeOneImage(path, fileName, S.foundDays{k}, p, S.qcFolder);
            catch ME
                appendLog(sprintf('  ERROR on %s: %s', fileName, ME.message)); continue;
            end
            if isempty(rowData)
                appendLog(sprintf('  (skip) %s is not a usable RGB image.', fileName)); continue;
            end
            resultsCell(end+1, :) = rowData; %#ok<AGROW>
            if ~isempty(qcName), S.qcFiles{end+1} = qcName; end %#ok<AGROW>
        end

        if isempty(resultsCell)
            uialert(fig, 'No images could be analyzed. See the log.', 'Nothing analyzed');
            S.runStatus.Text = 'Done - nothing analyzed.'; return;
        end

        varNames = {'ImageName','Day','SampleType','Well','Spot', ...
            'FocusScore','BlurFlag','LiveCount','DeadCount','TotalCount', ...
            'ViabilityPercent','DeadPercent', ...
            'LiveArea_px','DeadArea_px','MeanLiveArea_px','MeanDeadArea_px', ...
            'LiveAreaPercent','DeadAreaPercent'};
        T = cell2table(resultsCell, 'VariableNames', varNames);
        T = sortrows(T, {'Day','SampleType','Well','Spot'});
        S.resultsTable = T;
        S.allTable.Data = T;

        statVars = {'LiveCount','DeadCount','TotalCount','ViabilityPercent', ...
            'DeadPercent','LiveArea_px','DeadArea_px','MeanLiveArea_px', ...
            'MeanDeadArea_px','LiveAreaPercent','DeadAreaPercent'};
        % Group the 3 spots per well into one biological sample.
        S.summaryBySample = groupsummary(T, {'Day','SampleType','Well'}, {'mean','std'}, statVars);
        S.summaryByGroup  = groupsummary(T, {'Day','SampleType'}, {'mean','std'}, statVars);
        S.sampleTable.Data = S.summaryBySample;
        S.groupTable.Data  = S.summaryByGroup;

        f1 = fullfile(S.outputFolder, 'LiveDead_Viability_AllImages.csv');
        f2 = fullfile(S.outputFolder, 'LiveDead_Summary_BySample.csv');
        f3 = fullfile(S.outputFolder, 'LiveDead_Summary_ByGroup.csv');
        try
            writetable(T, f1); writetable(S.summaryBySample, f2); writetable(S.summaryByGroup, f3);
            appendLog(sprintf('Saved 3 CSV files to %s', S.outputFolder));
        catch ME
            uialert(fig, sprintf(['Could not write CSV files. If one is open in Excel, ' ...
                'close it and run again.\n\n%s'], ME.message), 'Write failed');
        end

        if ~isempty(S.qcFiles)
            S.qcDrop.Items = S.qcFiles; S.qcIndex = 1; S.qcDrop.Value = S.qcFiles{1}; showQC();
        else
            S.qcDrop.Items = {'(no overlay images yet)'};
        end

        % --- Area tab: overall live/dead area share + trend across days ---
        totLive = sum(T.LiveArea_px); totDead = sum(T.DeadArea_px);
        grand = totLive + totDead;
        if grand > 0
            liveShare = totLive/grand*100; deadShare = totDead/grand*100;
        else
            liveShare = NaN; deadShare = NaN;
        end
        S.areaSummary.Text = sprintf(['Overall cell-area split (all images pooled):   ' ...
            'live (green) = %.1f%%    dead (red) = %.1f%%   of total cell area.'], ...
            liveShare, deadShare);
        plotAreaTrend();

        S.resultsInfo.Text = sprintf('%d images analyzed. CSVs in: %s', height(T), S.outputFolder);
        appendLog(sprintf('Done. %d images analyzed.', height(T)));
        S.runStatus.Text = sprintf('Done. %d images analyzed.', height(T));
        markStepDone(5);
        markStepDone(6);
        showStep(6);
    end

    function plotAreaTrend()
        ax = S.areaAxes;
        cla(ax);
        T = S.resultsTable;
        if isempty(T)
            title(ax, 'Run the analysis to see the trend'); return;
        end
        days = unique(T.Day);
        dayNum = zeros(1, numel(days));
        for i = 1:numel(days)
            n = str2double(erase(days(i), 'D'));
            if isnan(n), n = i; end
            dayNum(i) = n;
        end
        [dayNum, order] = sort(dayNum); days = days(order);
        types = unique(T.SampleType);
        clr = lines(max(1, numel(types)));
        hold(ax, 'on');
        entries = {};
        for ti = 1:numel(types)
            yv = nan(1, numel(days));
            for di = 1:numel(days)
                m = (T.SampleType == types(ti)) & (T.Day == days(di));
                if any(m), yv(di) = mean(T.LiveAreaPercent(m), 'omitnan'); end
            end
            plot(ax, dayNum, yv, '-o', 'Color', clr(ti,:), 'LineWidth', 1.8, ...
                'MarkerFaceColor', clr(ti,:));
            entries{end+1} = char(types(ti)); %#ok<AGROW>
        end
        hold(ax, 'off');
        xlabel(ax, 'Day'); ylabel(ax, 'Live area (% of total cell area)');
        title(ax, 'Live-cell area share across days');
        xticks(ax, dayNum); ylim(ax, [0 100]); grid(ax, 'on');
        if ~isempty(entries), legend(ax, entries, 'Location', 'best'); end
    end

    function onOpenOutput(~, ~)
        if isempty(S.outputFolder) || ~isfolder(S.outputFolder)
            uialert(fig, 'No output folder yet. Run the analysis first.', 'No output'); return;
        end
        try
            if ispc, winopen(S.outputFolder);
            elseif ismac, system(['open "' S.outputFolder '"']);
            else, system(['xdg-open "' S.outputFolder '"']);
            end
        catch
            uialert(fig, S.outputFolder, 'Output folder');
        end
    end

    function onQCDropChanged(~, ~)
        idx = find(strcmp(S.qcDrop.Items, S.qcDrop.Value), 1);
        if ~isempty(idx), S.qcIndex = idx; showQC(); end
    end

    function stepQC(delta)
        if isempty(S.qcFiles), return; end
        S.qcIndex = max(1, min(numel(S.qcFiles), S.qcIndex + delta));
        S.qcDrop.Value = S.qcFiles{S.qcIndex};
        showQC();
    end

    function showQC()
        if isempty(S.qcFiles) || S.qcIndex < 1, return; end
        try
            img = imread(fullfile(S.qcFolder, S.qcFiles{S.qcIndex}));
            S.qcImgCurrent = img;
            showClickable(S.qcAxes, img, [S.qcFiles{S.qcIndex} '  (click to enlarge)']);
        catch ME
            title(S.qcAxes, ['Could not load: ' ME.message], 'Interpreter', 'none');
        end
    end

    function appendLog(txt)
        S.logArea.Value = [S.logArea.Value; {txt}]; drawnow;
    end

    % ---- parameter readers (nested so they see the control handles) ----
    function p = readBasicParams()
        p.mainFolder = strtrim(S.folderField.Value);
        p.dayFolders = splitTrim(S.dayField.Value);
        p.extensions = splitTrim(S.extField.Value);
    end

    function p = getParams()
        p = readBasicParams();
        p.saveQC        = S.saveQCBox.Value;
        p.autoBlur      = S.autoBlurBox.Value;
        p.autoThreshold = S.autoThreshBox.Value;
        p.autoSeg       = S.autoSegBox.Value;
        p.deblurMode    = S.deblurMode.Value;
        p.blurThreshold = S.blurThresh.Value;
        p.sharpenRadius = S.sharpenRadius.Value;
        p.sharpenAmount = S.sharpenAmount.Value;
        p.gaussianSigma = S.gaussSigma.Value;
        p.bgDiskRadius  = S.bgDisk.Value;
        p.useAdaptive   = S.adaptiveBox.Value;
        p.sensLive      = S.sensLive.Value;
        p.sensDead      = S.sensDead.Value;
        p.bgCutoff      = S.bgCutoff.Value;
        p.useWatershed   = S.useWatershed.Value;
        p.watershedH     = S.watershedH.Value;
        p.protectElong   = S.protectBox.Value;
        p.elongThreshold = S.elongThresh.Value;
        p.closingRadius  = S.closingRadius.Value;
        p.minLive        = S.minLive.Value;
        p.minDead        = S.minDead.Value;
        p.minSolidity    = S.minSolidity.Value;
        p.excludeBorder  = S.borderBox.Value;

        maxTxt = strtrim(S.maxAreaField.Value);
        if isempty(maxTxt) || any(strcmpi(maxTxt, {'inf', '+inf'}))
            p.maxArea = Inf;
        else
            p.maxArea = str2double(maxTxt);
            if isnan(p.maxArea)
                error('Max area must be a number or "Inf" (got "%s").', maxTxt);
            end
        end
    end

end  % ===================== end of main function =====================


%% ===================================================================
%% ======================= LOCAL FUNCTIONS ===========================
%% ===================================================================

function [rowOut, qcName] = analyzeOneImage(filePath, fileName, folderDayName, p, qcFolder)
    rowOut = {}; qcName = '';
    I = imread(filePath);
    if ndims(I) == 3 && size(I,3) > 3, I = I(:,:,1:3); end
    if ndims(I) ~= 3 || size(I,3) < 3, return; end

    I = im2double(I);
    redChan = I(:,:,1); greenChan = I(:,:,2);

    focusScore = computeFocusScore(greenChan);
    blurFlag = double(focusScore < p.blurThreshold);

    pEff = effectiveParams(greenChan, focusScore, p);   % per-image auto settings
    segLive = makeSegParams(pEff, p.sensLive, pEff.minLive);
    segDead = makeSegParams(pEff, p.sensDead, pEff.minDead);
    BW_live = segmentCells(greenChan, segLive);
    BW_dead = segmentCells(redChan,   segDead);
    BW_dead(BW_live & BW_dead) = 0;

    CC_live = bwconncomp(BW_live); CC_dead = bwconncomp(BW_dead);
    liveCount = CC_live.NumObjects; deadCount = CC_dead.NumObjects;
    totalCount = liveCount + deadCount;

    sLive = regionprops(CC_live, 'Area'); sDead = regionprops(CC_dead, 'Area');
    liveAreasPx = [sLive.Area]; deadAreasPx = [sDead.Area];
    liveAreaPx = sum(liveAreasPx); deadAreaPx = sum(deadAreasPx);
    meanLivePx = meanOrNaN(liveAreasPx); meanDeadPx = meanOrNaN(deadAreasPx);

    if totalCount > 0
        viabilityPercent = liveCount/totalCount*100;
        deadPercent      = deadCount/totalCount*100;
    else
        viabilityPercent = NaN; deadPercent = NaN;
    end
    % Area as a percentage of total cell area (no physical units needed).
    totArea = liveAreaPx + deadAreaPx;
    if totArea > 0
        liveAreaPercent = liveAreaPx/totArea*100;
        deadAreaPercent = deadAreaPx/totArea*100;
    else
        liveAreaPercent = NaN; deadAreaPercent = NaN;
    end

    [dayLabel, sampleType, well, spot] = parseFilename(fileName, folderDayName);

    rowOut = { string(fileName), string(dayLabel), string(sampleType), ...
        string(well), string(spot), ...
        focusScore, blurFlag, liveCount, deadCount, totalCount, ...
        viabilityPercent, deadPercent, ...
        liveAreaPx, deadAreaPx, meanLivePx, meanDeadPx, ...
        liveAreaPercent, deadAreaPercent };

    if p.saveQC
        qcImage = makeQCOverlay(I, BW_live, BW_dead, 1);
        [~, baseName, ~] = fileparts(fileName);
        qcName = [baseName '_overlay.png'];
        imwrite(qcImage, fullfile(qcFolder, qcName));
    end
end


function [pEff, info] = effectiveParams(greenChan, focusScore, p)
% Resolve the parameters actually used for THIS image, applying the per-image
% "Auto" logic for blur, thresholding, and segmentation where enabled.
    pEff = p;
    info = struct('deblurApplied', false, 'sharpenAmount', p.sharpenAmount, ...
        'thrMode', 'manual', 'medArea', NaN, 'medEcc', NaN, 'morph', '');

    % --- Blur / deblur ---
    if p.autoBlur
        pEff.applyDeblur = focusScore < p.blurThreshold;
        if p.blurThreshold > 0
            sev = max(0, (p.blurThreshold - focusScore) / p.blurThreshold);
        else
            sev = 0;
        end
        pEff.sharpenAmountEff = min(2.5, max(0.5, 0.8 + 1.6*sev));  % blurrier -> sharpen more
    else
        switch p.deblurMode
            case 'Always',           pEff.applyDeblur = true;
            case 'Auto (if blurry)', pEff.applyDeblur = focusScore < p.blurThreshold;
            otherwise,               pEff.applyDeblur = false;
        end
        pEff.sharpenAmountEff = p.sharpenAmount;
    end
    info.deblurApplied = pEff.applyDeblur;
    info.sharpenAmount = pEff.sharpenAmountEff;

    % --- Threshold ---
    pEff.autoThreshold = p.autoThreshold;
    if p.autoThreshold, info.thrMode = 'auto (Otsu)'; else, info.thrMode = 'manual'; end

    % --- Segmentation ---
    if p.autoSeg
        a = autoSegFromImage(greenChan, p);
        pEff.minLive        = a.minLive;
        pEff.minDead        = a.minDead;
        pEff.bgDiskRadius   = a.bgDiskRadius;
        pEff.useWatershed   = a.useWatershed;
        pEff.watershedH     = a.watershedH;
        pEff.protectElong   = a.protectElong;
        pEff.closingRadius  = a.closingRadius;
        pEff.elongThreshold = a.elongThreshold;
        info.medArea = a.medArea; info.medEcc = a.medEcc; info.morph = a.morph;
    end
end


function a = autoSegFromImage(greenChan, p)
% Estimate cell size/shape AND a background-disk radius that is LARGER than a
% cell, so the top-hat background subtraction preserves cells instead of
% erasing them. The size pass is done on the raw (smoothed) channel with Otsu
% so the bright cells are actually found.
    a.minLive = p.minLive; a.minDead = p.minDead;
    a.useWatershed = p.useWatershed; a.watershedH = p.watershedH;
    a.protectElong = p.protectElong; a.closingRadius = p.closingRadius;
    a.elongThreshold = p.elongThreshold; a.bgDiskRadius = p.bgDiskRadius;
    a.medArea = NaN; a.medEcc = NaN; a.morph = 'default';
    try
        g = imgaussfilt(greenChan, max(0.5, p.gaussianSigma));
        BWq = imbinarize(g);                 % Otsu on the raw channel finds bright cells
        BWq = bwareaopen(BWq, 15);
        BWq = imfill(BWq, 'holes');
        st = regionprops(BWq, 'Area', 'Eccentricity');
        if numel(st) >= 5
            areas = [st.Area]; eccs = [st.Eccentricity];
            a.medArea = median(areas); a.medEcc = median(eccs);
            cellRadius = sqrt(a.medArea / pi);
            % Background disk must exceed cell size so cells survive the top-hat.
            a.bgDiskRadius = max(40, round(3 * cellRadius));
            mn = max(20, round(0.12 * a.medArea));
            a.minLive = mn; a.minDead = max(10, round(0.8*mn));
            if a.medEcc >= 0.8
                a.morph = 'elongated';
                a.protectElong = true;  a.useWatershed = true;
                a.watershedH = 4;       a.closingRadius = 2;  a.elongThreshold = 0.85;
            else
                a.morph = 'round';
                a.protectElong = false; a.useWatershed = true;
                a.watershedH = 1;       a.closingRadius = 0;
            end
        end
    catch
        % keep defaults on any failure
    end
end


function sp = makeSegParams(pEff, sensitivity, minArea)
    sp.applyDeblur    = pEff.applyDeblur;
    sp.sharpenRadius  = pEff.sharpenRadius;
    sp.sharpenAmount  = pEff.sharpenAmountEff;
    sp.gaussianSigma  = pEff.gaussianSigma;
    sp.bgDiskRadius   = pEff.bgDiskRadius;
    sp.autoThreshold  = pEff.autoThreshold;
    sp.useAdaptive    = pEff.useAdaptive;
    sp.sensitivity    = sensitivity;
    sp.bgCutoff       = pEff.bgCutoff;
    sp.minArea        = minArea;
    sp.maxArea        = pEff.maxArea;
    sp.minSolidity    = pEff.minSolidity;
    sp.excludeBorder  = pEff.excludeBorder;
    sp.closingRadius  = pEff.closingRadius;
    sp.useWatershed   = pEff.useWatershed;
    sp.watershedH     = pEff.watershedH;
    sp.protectElong   = pEff.protectElong;
    sp.elongThreshold = pEff.elongThreshold;
end


function BW = segmentCells(channelImg, q)
    img = channelImg;
    if q.applyDeblur
        img = imsharpen(img, 'Radius', q.sharpenRadius, 'Amount', q.sharpenAmount);
        img = min(max(img, 0), 1);
    end

    imgSmooth = imgaussfilt(img, q.gaussianSigma);
    background = imopen(imgSmooth, strel('disk', q.bgDiskRadius));
    imgSub = imsubtract(imgSmooth, background);
    imgSub = mat2gray(imgSub);
    imgSub(imgSub < q.bgCutoff) = 0;

    if q.autoThreshold
        BW = imbinarize(imgSub);                 % Otsu, adapts to each image
    elseif q.useAdaptive
        T = adaptthresh(imgSub, q.sensitivity);
        BW = imbinarize(imgSub, T);
    else
        BW = imbinarize(imgSub);
    end

    BW = bwareaopen(BW, q.minArea);
    BW = imfill(BW, 'holes');

    if q.closingRadius > 0
        BW = imclose(BW, strel('disk', q.closingRadius));
    end
    if q.excludeBorder
        BW = imclearborder(BW);
    end

    if q.useWatershed && any(BW(:))
        D = -bwdist(~BW);
        D = imhmin(D, q.watershedH);
        Ld = watershed(D);
        splitLines = (Ld == 0) & BW;
        if q.protectElong
            CCpre = bwconncomp(BW);
            statsPre = regionprops(CCpre, 'Eccentricity', 'PixelIdxList');
            protectMask = false(size(BW));
            for k = 1:numel(statsPre)
                if statsPre(k).Eccentricity >= q.elongThreshold
                    protectMask(statsPre(k).PixelIdxList) = true;
                end
            end
            splitLines = splitLines & ~protectMask;
        end
        BW(splitLines) = 0;
    end

    BW = bwareaopen(BW, q.minArea);

    CC = bwconncomp(BW);
    stats = regionprops(CC, 'Area', 'Solidity', 'PixelIdxList');
    BW2 = false(size(BW));
    for k = 1:numel(stats)
        a = stats(k).Area; s = stats(k).Solidity;
        if a >= q.minArea && a <= q.maxArea && s >= q.minSolidity
            BW2(stats(k).PixelIdxList) = true;
        end
    end
    BW = BW2;
end


function f = computeFocusScore(grayImg)
    grayImg = im2double(grayImg);
    L = imfilter(grayImg, fspecial('laplacian', 0.2), 'replicate');
    f = var(L(:)) * 1e4;
end


function m = meanOrNaN(v)
    if isempty(v), m = NaN; else, m = mean(v); end
end


function s = ternStr(cond, a, b)
    if cond, s = a; else, s = b; end
end


function s = commaNum(x)
    s = regexprep(sprintf('%.0f', x), '\d{1,3}(?=(\d{3})+$)', '$0,');
end


function files = listImages(folderPath, patterns)
    files = [];
    if ~exist(folderPath, 'dir'), return; end
    for p = 1:numel(patterns)
        files = [files; dir(fullfile(folderPath, patterns{p}))]; %#ok<AGROW>
    end
end


function parts = splitTrim(str)
    if isempty(str), parts = {}; return; end
    raw = strsplit(str, ',');
    parts = {};
    for k = 1:numel(raw)
        t = strtrim(raw{k});
        if ~isempty(t), parts{end+1} = t; end %#ok<AGROW>
    end
end


function [dayLabel, sampleType, well, spot] = parseFilename(fileName, folderDayName)
% Parse names like  D1-CTRL-W1_1_overlay.tiff
%   D1   -> day
%   CTRL -> sample type (CTRL / PLA / RES)
%   W1   -> well
%   _1   -> spot (area) within the well; 3 spots are imaged per well
    [~, baseName, ~] = fileparts(fileName);

    dayLabel = ""; sampleType = "Unknown"; well = ""; spot = "";

    % --- Day: D<number>, not preceded by a letter ---
    tok = regexpi(baseName, '(?<![A-Za-z])D(\d+)', 'tokens', 'once');
    if ~isempty(tok)
        dayLabel = "D" + string(tok{1});
    else
        dnum = regexp(folderDayName, '\d+', 'match', 'once');
        if ~isempty(dnum), dayLabel = "D" + string(dnum);
        else,             dayLabel = string(folderDayName);
        end
    end

    % --- Sample type ---
    st = regexpi(baseName, '(CTRL|PLA|RES)', 'match', 'once');
    if ~isempty(st)
        switch upper(st)
            case 'CTRL', sampleType = "Control";
            case 'PLA',  sampleType = "PLA";
            case 'RES',  sampleType = "Resin";
        end
    end

    % --- Well + spot: W<well> then a separator then <spot> (e.g. W1_1) ---
    ws = regexpi(baseName, '(?<![A-Za-z])W(\d+)[ _\-]+(\d+)', 'tokens', 'once');
    if ~isempty(ws)
        well = "W" + string(ws{1});
        spot = string(ws{2});
    else
        w = regexpi(baseName, '(?<![A-Za-z])W(\d+)', 'tokens', 'once');
        if ~isempty(w), well = "W" + string(w{1}); end
        % spot fallback: a trailing _<number> (optionally before "overlay")
        s = regexpi(baseName, '_(\d+)(?=[_\-]*overlay|$)', 'tokens', 'once');
        if ~isempty(s), spot = string(s{1}); end
    end
end


function qcImage = makeQCOverlay(originalRGB, BW_live, BW_dead, thickness)
    if nargin < 4 || isempty(thickness), thickness = 0; end
    if size(originalRGB,3) > 3, originalRGB = originalRGB(:,:,1:3); end
    base = im2uint8(originalRGB);
    if ndims(base) ~= 3 || size(base,3) ~= 3
        error('QC image is not RGB after conversion.');
    end
    qcImage = base;
    livePerim = bwperim(BW_live);
    deadPerim = bwperim(BW_dead);
    if thickness > 0                       % thicken outlines so each cell is distinct
        se = strel('disk', thickness);
        livePerim = imdilate(livePerim, se);
        deadPerim = imdilate(deadPerim, se);
    end
    rP = qcImage(:,:,1); gP = qcImage(:,:,2); bP = qcImage(:,:,3);
    % Contrasting outlines so they show up on top of the fluorescence:
    %   live -> yellow (255,255,0),  dead -> cyan (0,255,255)
    rP(livePerim) = 255; gP(livePerim) = 255; bP(livePerim) = 0;
    rP(deadPerim) = 0;   gP(deadPerim) = 255; bP(deadPerim) = 255;
    qcImage(:,:,1) = rP; qcImage(:,:,2) = gP; qcImage(:,:,3) = bP;
end


function closeIfValid(dlg)
    if isvalid(dlg), close(dlg); end
end


function html = instructionsHTML()
    html = ['<!DOCTYPE html><html><head><style>' ...
        'body{font-family:Georgia,"Times New Roman",serif;color:#3a2236;' ...
        'background:#ffffff;margin:0;padding:14px 18px;line-height:1.5;}' ...
        'h2{color:#c74573;margin:0 0 6px 0;}' ...
        'h3{color:#4a2a52;margin:14px 0 4px 0;}' ...
        'ol{margin:4px 0 4px 20px;padding:0;} li{margin:5px 0;}' ...
        '.tag{display:inline-block;background:#f1e3ea;color:#7a2c4b;' ...
        'border-radius:5px;padding:1px 7px;margin-right:5px;font-weight:bold;}' ...
        '.note{background:#f7eef3;border-left:4px solid #c74573;padding:8px 12px;' ...
        'margin:10px 0;border-radius:4px;}' ...
        '</style></head><body>' ...
        '<h2>Live / Dead Viability Analysis</h2>' ...
        '<p>Counts live (green / Calcein&nbsp;AM) and dead (red / PI) cells, ' ...
        'measures their area, and exports per-image and summary tables. ' ...
        'Work through the steps on the left.</p>' ...
        '<h3>Steps</h3><ol>' ...
        '<li><span class="tag">1</span>Pick the main folder and scan for images.</li>' ...
        '<li><span class="tag">2</span>Set focus / deblur handling for soft images.</li>' ...
        '<li><span class="tag">3</span>Tune the live and dead thresholds.</li>' ...
        '<li><span class="tag">4</span>Set splitting (fibroblast-aware) and area filters.</li>' ...
        '<li><span class="tag">5</span>Run the full batch.</li>' ...
        '<li><span class="tag">6</span>Review tables, the area-% graph, and the overlay images; export CSVs.</li>' ...
        '</ol>' ...
        '<div class="note"><b>Folder layout:</b> a main folder containing ' ...
        '<i>Day 1</i>, <i>Day 2</i>, <i>Day 3</i> sub-folders of RGB images. ' ...
        'Filenames like <i>D1-CTRL-W1_1_overlay.tiff</i> are parsed into: ' ...
        '<b>D1</b> = day, <b>CTRL</b> = sample type (CTRL / PLA / RES), ' ...
        '<b>W1</b> = well, and <b>_1</b> = spot (imaging area) within that well. ' ...
        'Three spots are taken per well, and the "by sample" summary pools the ' ...
        'three spots of each well.</div>' ...
        '<div class="note"><b>Auto settings:</b> Steps&nbsp;2, 3, and 4 default to ' ...
        '<b>Auto</b>, which reads each image and adapts the deblur, threshold, and ' ...
        'cell size/shape settings on its own &mdash; so the numbers differ a little ' ...
        'from image to image. Uncheck the Auto box in any of those steps to set the ' ...
        'values by hand. The preview shows what Auto chose for the selected image.</div>' ...
        '<div class="note"><b>Fibroblasts:</b> with Auto off in Step&nbsp;4, keep ' ...
        '"Elongated (fibroblast)" selected so single elongated cells are not ' ...
        'split at their thin tails. Lower the elongation threshold if real ' ...
        'cells still split; raise it if clumps stop separating.</div>' ...
        '</body></html>'];
end
