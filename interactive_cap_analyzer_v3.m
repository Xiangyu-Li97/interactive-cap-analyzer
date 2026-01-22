function interactive_cap_analyzer_v3(filepath, fs, artifact_time)
% INTERACTIVE_CAP_ANALYZER_V3 - Interactive tool for vagus nerve CAP analysis
%
% Features:
%   - Adjustable detection threshold with real-time preview
%   - Manual spike addition/deletion by clicking
%   - Navigate through the recording
%   - AUC (Area Under Curve) calculation for fiber recruitment estimation
%   - Export results when done
%
% Usage:
%   interactive_cap_analyzer_v3('data.tme', 20000, 3)
%
% Controls:
%   - Threshold slider: adjust detection threshold
%   - Add Mode button: enable adding spikes by clicking
%   - Delete Mode button: enable deleting spikes by clicking
%   - Navigation buttons: move through recording
%   - Auto Detect: re-detect spikes with current threshold
%   - Export: save results to files
%
% NEW in v3:
%   - AUC (Area Under Curve) calculation for each spike
%   - AUC_positive: integral of positive phase
%   - AUC_negative: integral of negative phase  
%   - AUC_total: total absolute area (fiber recruitment indicator)

%% Load and preprocess data
fprintf('Loading data...\n');

fid = fopen(filepath, 'rb');
file_data = fread(fid, inf, 'uint8');
fclose(fid);

data_bytes = file_data(4097:end);
if mod(length(data_bytes), 2) ~= 0
    data_bytes = data_bytes(1:end-1);
end
data_raw = double(typecast(uint8(data_bytes), 'int16'));

% Remove artifact
artifact_samples = artifact_time * fs;
data = data_raw(artifact_samples+1:end);
data = data - median(data);

total_time = length(data) / fs;
time_vec = (0:length(data)-1) / fs;

fprintf('Data loaded: %.2f seconds\n', total_time);

%% Initialize spike detection with low threshold
noise_mad = median(abs(data - median(data)));
noise_level = noise_mad * 1.4826;
initial_threshold = noise_level * 2;

% Detect initial spikes
[spike_locs, spike_amps] = detect_spikes_local(data, fs, initial_threshold);
fprintf('Initial detection: %d spikes\n', length(spike_locs));

%% Create GUI
fig = figure('Name', 'Interactive CAP Analyzer v3 (with AUC)', ...
    'Position', [50, 50, 1400, 800], ...
    'NumberTitle', 'off');

% Store all data in a struct
appdata = struct();
appdata.data = data;
appdata.time_vec = time_vec;
appdata.fs = fs;
appdata.spike_locs = spike_locs;
appdata.spike_amps = spike_amps;
appdata.threshold = initial_threshold;
appdata.noise_level = noise_level;
appdata.window_start = 0;
appdata.window_size = 1;
appdata.filepath = filepath;
appdata.total_time = total_time;
appdata.mode = 'navigate';  % 'navigate', 'add', 'delete'

guidata(fig, appdata);

% Main axes for signal display
ax_main = axes('Parent', fig, 'Position', [0.05, 0.35, 0.9, 0.55]);
setappdata(fig, 'ax_main', ax_main);

% Overview axes
ax_overview = axes('Parent', fig, 'Position', [0.05, 0.08, 0.9, 0.12]);
setappdata(fig, 'ax_overview', ax_overview);

%% Control panel
panel_y = 0.22;

% Threshold control
uicontrol('Style', 'text', 'String', 'Threshold:', ...
    'Units', 'normalized', 'Position', [0.05, panel_y, 0.06, 0.03], ...
    'HorizontalAlignment', 'right');

slider_thresh = uicontrol('Style', 'slider', ...
    'Min', noise_level*0.5, 'Max', noise_level*10, 'Value', initial_threshold, ...
    'Units', 'normalized', 'Position', [0.12, panel_y, 0.12, 0.03], ...
    'Callback', @threshold_callback);
setappdata(fig, 'slider_thresh', slider_thresh);

txt_thresh = uicontrol('Style', 'text', 'String', sprintf('%.1f', initial_threshold), ...
    'Units', 'normalized', 'Position', [0.25, panel_y, 0.04, 0.03]);
setappdata(fig, 'txt_thresh', txt_thresh);

% Mode buttons
btn_add = uicontrol('Style', 'togglebutton', 'String', 'Add Mode', ...
    'Units', 'normalized', 'Position', [0.30, panel_y, 0.06, 0.03], ...
    'Callback', @add_mode_callback, ...
    'BackgroundColor', [0.9, 0.9, 0.9]);
setappdata(fig, 'btn_add', btn_add);

btn_delete = uicontrol('Style', 'togglebutton', 'String', 'Delete Mode', ...
    'Units', 'normalized', 'Position', [0.37, panel_y, 0.07, 0.03], ...
    'Callback', @delete_mode_callback, ...
    'BackgroundColor', [0.9, 0.9, 0.9]);
setappdata(fig, 'btn_delete', btn_delete);

% Window size control
uicontrol('Style', 'text', 'String', 'Window:', ...
    'Units', 'normalized', 'Position', [0.45, panel_y, 0.04, 0.03], ...
    'HorizontalAlignment', 'right');

popup_window = uicontrol('Style', 'popupmenu', ...
    'String', {'0.5s', '1s', '2s', '5s', '10s', '30s'}, ...
    'Value', 2, ...
    'Units', 'normalized', 'Position', [0.50, panel_y, 0.05, 0.03], ...
    'Callback', @window_callback);

% Navigation buttons
uicontrol('Style', 'pushbutton', 'String', '|<', ...
    'Units', 'normalized', 'Position', [0.56, panel_y, 0.025, 0.03], ...
    'Callback', @(~,~) nav_callback(fig, 'start'));

uicontrol('Style', 'pushbutton', 'String', '<<', ...
    'Units', 'normalized', 'Position', [0.585, panel_y, 0.025, 0.03], ...
    'Callback', @(~,~) nav_callback(fig, 'back_big'));

uicontrol('Style', 'pushbutton', 'String', '<', ...
    'Units', 'normalized', 'Position', [0.61, panel_y, 0.025, 0.03], ...
    'Callback', @(~,~) nav_callback(fig, 'back'));

uicontrol('Style', 'pushbutton', 'String', '>', ...
    'Units', 'normalized', 'Position', [0.635, panel_y, 0.025, 0.03], ...
    'Callback', @(~,~) nav_callback(fig, 'forward'));

uicontrol('Style', 'pushbutton', 'String', '>>', ...
    'Units', 'normalized', 'Position', [0.66, panel_y, 0.025, 0.03], ...
    'Callback', @(~,~) nav_callback(fig, 'forward_big'));

uicontrol('Style', 'pushbutton', 'String', '>|', ...
    'Units', 'normalized', 'Position', [0.685, panel_y, 0.025, 0.03], ...
    'Callback', @(~,~) nav_callback(fig, 'end'));

% Action buttons
uicontrol('Style', 'pushbutton', 'String', 'Auto Detect', ...
    'Units', 'normalized', 'Position', [0.72, panel_y, 0.07, 0.03], ...
    'Callback', @auto_detect_callback, ...
    'BackgroundColor', [0.7, 0.9, 0.7]);

uicontrol('Style', 'pushbutton', 'String', 'Clear All', ...
    'Units', 'normalized', 'Position', [0.80, panel_y, 0.05, 0.03], ...
    'Callback', @clear_callback, ...
    'BackgroundColor', [1, 0.8, 0.8]);

uicontrol('Style', 'pushbutton', 'String', 'Analyze', ...
    'Units', 'normalized', 'Position', [0.86, panel_y, 0.05, 0.03], ...
    'Callback', @analyze_callback, ...
    'BackgroundColor', [0.8, 0.8, 1]);

uicontrol('Style', 'pushbutton', 'String', 'Export', ...
    'Units', 'normalized', 'Position', [0.92, panel_y, 0.04, 0.03], ...
    'Callback', @export_callback, ...
    'BackgroundColor', [1, 1, 0.7]);

% Status text
txt_status = uicontrol('Style', 'text', ...
    'String', sprintf('Mode: Navigate | Spikes: %d', length(spike_locs)), ...
    'Units', 'normalized', 'Position', [0.05, 0.26, 0.9, 0.03], ...
    'HorizontalAlignment', 'left', 'FontSize', 10, 'FontWeight', 'bold');
setappdata(fig, 'txt_status', txt_status);

% Instructions
uicontrol('Style', 'text', ...
    'String', 'Click "Add Mode" then click on peaks to add | Click "Delete Mode" then click on red dots to remove | v3: Now with AUC calculation!', ...
    'Units', 'normalized', 'Position', [0.05, 0.01, 0.9, 0.02], ...
    'HorizontalAlignment', 'center', 'FontSize', 9, 'ForegroundColor', [0.3, 0.3, 0.3]);

% Initial plot
update_display(fig);

fprintf('Interactive analyzer ready (v3 with AUC).\n');
fprintf('  1. Click "Add Mode" to add spikes by clicking\n');
fprintf('  2. Click "Delete Mode" to remove spikes by clicking\n');
fprintf('  3. Use slider to adjust threshold\n');
fprintf('  4. Click "Auto Detect" to re-detect with new threshold\n');
fprintf('  5. AUC will be calculated for each spike in Analyze/Export\n');

end

%% ========== HELPER FUNCTIONS ==========

function [locs, amps] = detect_spikes_local(data, fs, threshold)
    min_dist = round(0.005 * fs);
    [amps, locs] = findpeaks(data, ...
        'MinPeakHeight', threshold, ...
        'MinPeakDistance', min_dist, ...
        'MinPeakProminence', threshold * 0.3);
end

%% ========== AUC CALCULATION FUNCTION ==========
function [auc_pos, auc_neg, auc_total, auc_rectified] = calculate_spike_auc(data, spike_idx, fs, window_ms)
    % CALCULATE_SPIKE_AUC - Calculate area under curve for a spike
    %
    % Inputs:
    %   data - signal data
    %   spike_idx - index of spike peak
    %   fs - sampling rate
    %   window_ms - window size in ms (default: 15ms each side)
    %
    % Outputs:
    %   auc_pos - area of positive phase (above baseline)
    %   auc_neg - area of negative phase (below baseline)
    %   auc_total - net area (positive - negative)
    %   auc_rectified - total absolute area (indicator of fiber recruitment)
    
    if nargin < 4
        window_ms = 15;  % 15ms window on each side
    end
    
    window_samples = round(window_ms * fs / 1000);
    
    % Extract window around spike
    win_start = max(1, spike_idx - window_samples);
    win_end = min(length(data), spike_idx + window_samples);
    waveform = data(win_start:win_end);
    
    % Time step for integration (in seconds)
    dt = 1 / fs;
    
    % Calculate baseline as the mean of the first and last 10% of the window
    n_pts = length(waveform);
    baseline_pts = max(1, round(n_pts * 0.1));
    baseline = mean([waveform(1:baseline_pts); waveform(end-baseline_pts+1:end)]);
    
    % Subtract baseline
    wf_corrected = waveform - baseline;
    
    % Separate positive and negative parts
    pos_part = wf_corrected;
    pos_part(pos_part < 0) = 0;
    
    neg_part = wf_corrected;
    neg_part(neg_part > 0) = 0;
    
    % Calculate areas using trapezoidal integration
    % Units: amplitude * time (e.g., mV*ms or pA*ms)
    auc_pos = trapz(pos_part) * dt * 1000;  % Convert to ms
    auc_neg = abs(trapz(neg_part)) * dt * 1000;  % Absolute value
    auc_total = auc_pos - auc_neg;  % Net area
    auc_rectified = auc_pos + auc_neg;  % Total absolute area (fiber recruitment)
end

function update_display(fig)
    appdata = guidata(fig);
    ax_main = getappdata(fig, 'ax_main');
    ax_overview = getappdata(fig, 'ax_overview');
    txt_status = getappdata(fig, 'txt_status');
    
    data = appdata.data;
    time_vec = appdata.time_vec;
    spike_locs = appdata.spike_locs;
    spike_amps = appdata.spike_amps;
    threshold = appdata.threshold;
    window_start = appdata.window_start;
    window_size = appdata.window_size;
    total_time = appdata.total_time;
    fs = appdata.fs;
    mode = appdata.mode;
    
    % Calculate window indices
    win_start_idx = max(1, round(window_start * fs) + 1);
    win_end_idx = min(length(data), round((window_start + window_size) * fs));
    
    % Main plot
    axes(ax_main);
    cla(ax_main);
    
    % Plot signal
    plot(ax_main, time_vec(win_start_idx:win_end_idx), data(win_start_idx:win_end_idx), ...
        'b-', 'LineWidth', 0.5, 'HitTest', 'off');
    hold(ax_main, 'on');
    
    % Plot threshold
    plot(ax_main, [window_start, window_start+window_size], [threshold, threshold], ...
        'g--', 'LineWidth', 1.5, 'HitTest', 'off');
    plot(ax_main, [window_start, window_start+window_size], [-threshold, -threshold], ...
        'g--', 'LineWidth', 1.5, 'HitTest', 'off');
    
    % Plot detected spikes in current window
    spikes_in_window = spike_locs >= win_start_idx & spike_locs <= win_end_idx;
    if any(spikes_in_window)
        spike_times = time_vec(spike_locs(spikes_in_window));
        spike_vals = spike_amps(spikes_in_window);
        scatter(ax_main, spike_times, spike_vals, 100, 'r', 'filled', ...
            'MarkerEdgeColor', 'k', 'LineWidth', 1, ...
            'ButtonDownFcn', @spike_click_callback);
    end
    
    hold(ax_main, 'off');
    
    xlabel(ax_main, 'Time (s)');
    ylabel(ax_main, 'Amplitude');
    
    % Mode indicator in title
    mode_str = upper(mode);
    if strcmp(mode, 'add')
        mode_color = 'green';
    elseif strcmp(mode, 'delete')
        mode_color = 'red';
    else
        mode_color = 'black';
    end
    title(ax_main, sprintf('[%s MODE] Time: %.2f - %.2f s | Spikes in view: %d | Total: %d', ...
        mode_str, window_start, window_start + window_size, sum(spikes_in_window), length(spike_locs)), ...
        'Color', mode_color);
    
    xlim(ax_main, [window_start, window_start + window_size]);
    
    % Auto Y-axis
    win_data = data(win_start_idx:win_end_idx);
    y_range = max(abs(win_data)) * 1.2;
    if y_range > 0
        ylim(ax_main, [-y_range, y_range]);
    end
    
    grid(ax_main, 'on');
    
    % Set callback for clicking on axes (for adding spikes)
    set(ax_main, 'ButtonDownFcn', @axes_click_callback);
    
    % Overview plot
    axes(ax_overview);
    cla(ax_overview);
    
    ds_factor = max(1, floor(length(data) / 5000));
    data_ds = data(1:ds_factor:end);
    time_ds = time_vec(1:ds_factor:end);
    
    plot(ax_overview, time_ds, data_ds, 'b-', 'LineWidth', 0.3);
    hold(ax_overview, 'on');
    
    % Mark current window
    y_lim = max(abs(data_ds)) * 1.1;
    patch(ax_overview, ...
        [window_start, window_start+window_size, window_start+window_size, window_start], ...
        [-y_lim, -y_lim, y_lim, y_lim], ...
        'r', 'FaceAlpha', 0.2, 'EdgeColor', 'r', 'LineWidth', 1.5);
    
    hold(ax_overview, 'off');
    
    xlim(ax_overview, [0, total_time]);
    ylim(ax_overview, [-y_lim, y_lim]);
    xlabel(ax_overview, 'Time (s)');
    title(ax_overview, 'Overview (click to navigate)');
    
    set(ax_overview, 'ButtonDownFcn', @overview_click_callback);
    
    % Update status
    set(txt_status, 'String', sprintf('Mode: %s | Total Spikes: %d | Threshold: %.1f', ...
        upper(mode), length(spike_locs), threshold));
end

function threshold_callback(src, ~)
    fig = ancestor(src, 'figure');
    appdata = guidata(fig);
    txt_thresh = getappdata(fig, 'txt_thresh');
    
    appdata.threshold = get(src, 'Value');
    set(txt_thresh, 'String', sprintf('%.1f', appdata.threshold));
    
    guidata(fig, appdata);
    update_display(fig);
end

function add_mode_callback(src, ~)
    fig = ancestor(src, 'figure');
    appdata = guidata(fig);
    btn_delete = getappdata(fig, 'btn_delete');
    
    if get(src, 'Value') == 1
        appdata.mode = 'add';
        set(src, 'BackgroundColor', [0.5, 1, 0.5]);
        set(btn_delete, 'Value', 0, 'BackgroundColor', [0.9, 0.9, 0.9]);
    else
        appdata.mode = 'navigate';
        set(src, 'BackgroundColor', [0.9, 0.9, 0.9]);
    end
    
    guidata(fig, appdata);
    update_display(fig);
end

function delete_mode_callback(src, ~)
    fig = ancestor(src, 'figure');
    appdata = guidata(fig);
    btn_add = getappdata(fig, 'btn_add');
    
    if get(src, 'Value') == 1
        appdata.mode = 'delete';
        set(src, 'BackgroundColor', [1, 0.5, 0.5]);
        set(btn_add, 'Value', 0, 'BackgroundColor', [0.9, 0.9, 0.9]);
    else
        appdata.mode = 'navigate';
        set(src, 'BackgroundColor', [0.9, 0.9, 0.9]);
    end
    
    guidata(fig, appdata);
    update_display(fig);
end

function window_callback(src, ~)
    fig = ancestor(src, 'figure');
    appdata = guidata(fig);
    
    sizes = [0.5, 1, 2, 5, 10, 30];
    appdata.window_size = sizes(get(src, 'Value'));
    
    if appdata.window_start + appdata.window_size > appdata.total_time
        appdata.window_start = max(0, appdata.total_time - appdata.window_size);
    end
    
    guidata(fig, appdata);
    update_display(fig);
end

function nav_callback(fig, direction)
    appdata = guidata(fig);
    
    switch direction
        case 'start'
            appdata.window_start = 0;
        case 'end'
            appdata.window_start = max(0, appdata.total_time - appdata.window_size);
        case 'back'
            appdata.window_start = max(0, appdata.window_start - appdata.window_size * 0.5);
        case 'forward'
            appdata.window_start = min(appdata.total_time - appdata.window_size, ...
                appdata.window_start + appdata.window_size * 0.5);
        case 'back_big'
            appdata.window_start = max(0, appdata.window_start - appdata.window_size);
        case 'forward_big'
            appdata.window_start = min(appdata.total_time - appdata.window_size, ...
                appdata.window_start + appdata.window_size);
    end
    
    guidata(fig, appdata);
    update_display(fig);
end

function overview_click_callback(src, event)
    fig = ancestor(src, 'figure');
    appdata = guidata(fig);
    
    click_point = event.IntersectionPoint;
    click_time = click_point(1);
    
    appdata.window_start = max(0, min(appdata.total_time - appdata.window_size, ...
        click_time - appdata.window_size/2));
    
    guidata(fig, appdata);
    update_display(fig);
end

function axes_click_callback(src, event)
    fig = ancestor(src, 'figure');
    appdata = guidata(fig);
    
    if ~strcmp(appdata.mode, 'add')
        return;
    end
    
    click_point = event.IntersectionPoint;
    click_time = click_point(1);
    
    click_idx = round(click_time * appdata.fs);
    
    search_window = round(0.01 * appdata.fs);
    search_start = max(1, click_idx - search_window);
    search_end = min(length(appdata.data), click_idx + search_window);
    
    [peak_val, rel_idx] = max(appdata.data(search_start:search_end));
    peak_idx = search_start + rel_idx - 1;
    
    if ~any(abs(appdata.spike_locs - peak_idx) < round(0.003 * appdata.fs))
        appdata.spike_locs = [appdata.spike_locs; peak_idx];
        appdata.spike_amps = [appdata.spike_amps; peak_val];
        
        [appdata.spike_locs, sort_idx] = sort(appdata.spike_locs);
        appdata.spike_amps = appdata.spike_amps(sort_idx);
        
        guidata(fig, appdata);
        update_display(fig);
        
        fprintf('Added spike at %.3f s\n', peak_idx / appdata.fs);
    end
end

function spike_click_callback(src, event)
    fig = ancestor(src, 'figure');
    appdata = guidata(fig);
    
    if ~strcmp(appdata.mode, 'delete')
        return;
    end
    
    click_point = event.IntersectionPoint;
    click_time = click_point(1);
    click_idx = round(click_time * appdata.fs);
    
    [~, nearest_idx] = min(abs(appdata.spike_locs - click_idx));
    
    if abs(appdata.spike_locs(nearest_idx) - click_idx) < round(0.01 * appdata.fs)
        removed_time = appdata.spike_locs(nearest_idx) / appdata.fs;
        appdata.spike_locs(nearest_idx) = [];
        appdata.spike_amps(nearest_idx) = [];
        
        guidata(fig, appdata);
        update_display(fig);
        
        fprintf('Removed spike at %.3f s\n', removed_time);
    end
end

function auto_detect_callback(src, ~)
    fig = ancestor(src, 'figure');
    appdata = guidata(fig);
    
    [spike_locs, spike_amps] = detect_spikes_local(appdata.data, appdata.fs, appdata.threshold);
    
    appdata.spike_locs = spike_locs;
    appdata.spike_amps = spike_amps;
    
    guidata(fig, appdata);
    update_display(fig);
    
    fprintf('Auto-detected %d spikes with threshold %.1f\n', length(spike_locs), appdata.threshold);
end

function clear_callback(src, ~)
    fig = ancestor(src, 'figure');
    appdata = guidata(fig);
    
    choice = questdlg('Clear all detected spikes?', 'Confirm', 'Yes', 'No', 'No');
    if strcmp(choice, 'Yes')
        appdata.spike_locs = [];
        appdata.spike_amps = [];
        guidata(fig, appdata);
        update_display(fig);
        fprintf('All spikes cleared.\n');
    end
end

function analyze_callback(src, ~)
    fig = ancestor(src, 'figure');
    appdata = guidata(fig);
    
    spike_locs = appdata.spike_locs;
    spike_amps = appdata.spike_amps;
    data = appdata.data;
    fs = appdata.fs;
    
    if isempty(spike_locs)
        msgbox('No spikes detected.', 'Warning');
        return;
    end
    
    n_spikes = length(spike_locs);
    spike_times = spike_locs / fs;
    total_time = length(data) / fs;
    
    % ISI
    if n_spikes > 1
        isi_ms = diff(spike_times) * 1000;
        mean_isi = mean(isi_ms);
        std_isi = std(isi_ms);
        cv_isi = std_isi / mean_isi;
    else
        isi_ms = [];
        mean_isi = NaN;
        cv_isi = NaN;
    end
    
    % Half-widths and AUC
    half_widths = zeros(n_spikes, 1);
    auc_pos = zeros(n_spikes, 1);
    auc_neg = zeros(n_spikes, 1);
    auc_total = zeros(n_spikes, 1);
    auc_rectified = zeros(n_spikes, 1);
    
    spike_window = round(0.015 * fs);
    
    fprintf('Calculating spike parameters and AUC...\n');
    
    for i = 1:n_spikes
        idx = spike_locs(i);
        win_start = max(1, idx - spike_window);
        win_end = min(length(data), idx + spike_window);
        window = data(win_start:win_end);
        
        % Half-width calculation
        local_idx = idx - win_start + 1;
        if local_idx > length(window) || local_idx < 1
            half_widths(i) = NaN;
        else
            peak_val = window(local_idx);
            half_val = peak_val / 2;
            
            pre_cross = find(window(1:local_idx) < half_val, 1, 'last');
            post_cross = find(window(local_idx:end) < half_val, 1, 'first');
            
            if ~isempty(pre_cross) && ~isempty(post_cross)
                half_widths(i) = ((local_idx - pre_cross) + post_cross) * 1000 / fs;
            else
                half_widths(i) = NaN;
            end
        end
        
        % AUC calculation
        [auc_pos(i), auc_neg(i), auc_total(i), auc_rectified(i)] = ...
            calculate_spike_auc(data, idx, fs, 15);
    end
    
    mean_hw = nanmean(half_widths);
    mean_auc_rect = nanmean(auc_rectified);
    
    % Results figure
    figure('Name', 'Analysis Results (with AUC)', 'Position', [100, 100, 1400, 900]);
    
    % Firing rate
    subplot(3,4,1);
    bin_size = 1;
    n_bins = ceil(total_time / bin_size);
    binned_rate = zeros(n_bins, 1);
    for i = 1:n_bins
        bin_start = (i-1) * bin_size;
        bin_end = i * bin_size;
        binned_rate(i) = sum(spike_times >= bin_start & spike_times < bin_end);
    end
    bar((0:n_bins-1) + 0.5, binned_rate, 1, 'FaceColor', [0.3, 0.5, 0.8]);
    xlabel('Time (s)');
    ylabel('Spikes/s');
    title(sprintf('Firing Rate (Mean: %.2f Hz)', n_spikes/total_time));
    
    % ISI
    subplot(3,4,2);
    if ~isempty(isi_ms)
        histogram(isi_ms(isi_ms < prctile(isi_ms, 99)), 50, 'FaceColor', [0.3, 0.8, 0.5]);
        hold on; xline(mean_isi, 'r--', 'LineWidth', 2); hold off;
    end
    xlabel('ISI (ms)');
    ylabel('Count');
    title(sprintf('ISI (Mean: %.2f ms, CV: %.2f)', mean_isi, cv_isi));
    
    % Half-width
    subplot(3,4,3);
    valid_hw = half_widths(~isnan(half_widths));
    if ~isempty(valid_hw)
        histogram(valid_hw, 30, 'FaceColor', [1, 0.5, 0.3]);
        hold on; xline(mean_hw, 'r--', 'LineWidth', 2); hold off;
    end
    xlabel('Half-Width (ms)');
    ylabel('Count');
    title(sprintf('Half-Width (Mean: %.2f ms)', mean_hw));
    
    % Amplitude
    subplot(3,4,4);
    histogram(spike_amps, 30, 'FaceColor', [0.5, 0.3, 0.8]);
    hold on; xline(mean(spike_amps), 'r--', 'LineWidth', 2); hold off;
    xlabel('Amplitude');
    ylabel('Count');
    title(sprintf('Amplitude (Mean: %.1f)', mean(spike_amps)));
    
    % AUC Positive
    subplot(3,4,5);
    histogram(auc_pos, 30, 'FaceColor', [0.2, 0.7, 0.2]);
    hold on; xline(nanmean(auc_pos), 'r--', 'LineWidth', 2); hold off;
    xlabel('AUC Positive (amplitude*ms)');
    ylabel('Count');
    title(sprintf('AUC+ (Mean: %.1f)', nanmean(auc_pos)));
    
    % AUC Negative
    subplot(3,4,6);
    histogram(auc_neg, 30, 'FaceColor', [0.8, 0.2, 0.2]);
    hold on; xline(nanmean(auc_neg), 'r--', 'LineWidth', 2); hold off;
    xlabel('AUC Negative (amplitude*ms)');
    ylabel('Count');
    title(sprintf('AUC- (Mean: %.1f)', nanmean(auc_neg)));
    
    % AUC Rectified (Total absolute area - fiber recruitment indicator)
    subplot(3,4,7);
    histogram(auc_rectified, 30, 'FaceColor', [0.9, 0.6, 0.1]);
    hold on; xline(mean_auc_rect, 'r--', 'LineWidth', 2); hold off;
    xlabel('AUC Rectified (amplitude*ms)');
    ylabel('Count');
    title(sprintf('AUC Total (Fiber Recruitment)\nMean: %.1f', mean_auc_rect));
    
    % AUC over time
    subplot(3,4,8);
    plot(spike_times, auc_rectified, 'o-', 'MarkerSize', 3, 'Color', [0.9, 0.6, 0.1]);
    xlabel('Time (s)');
    ylabel('AUC Rectified');
    title('Fiber Recruitment Over Time');
    
    % Waveforms
    subplot(3,4,9);
    hold on;
    t_wf = linspace(-15, 15, 2*spike_window+1);
    all_wf = NaN(min(200, n_spikes), 2*spike_window+1);
    
    for i = 1:min(200, n_spikes)
        idx = spike_locs(i);
        win_start = max(1, idx - spike_window);
        win_end = min(length(data), idx + spike_window);
        wf = data(win_start:win_end);
        
        if length(wf) == 2*spike_window+1
            all_wf(i,:) = wf;
            plot(t_wf, wf, 'b-', 'LineWidth', 0.3, 'Color', [0.3, 0.5, 0.8, 0.15]);
        end
    end
    
    mean_wf = nanmean(all_wf, 1);
    plot(t_wf, mean_wf, 'r-', 'LineWidth', 2.5);
    xline(0, 'k--'); yline(0, 'k--');
    hold off;
    xlabel('Time (ms)');
    ylabel('Amplitude');
    title('Waveform Overlay');
    
    % AUC vs Amplitude scatter
    subplot(3,4,10);
    scatter(spike_amps, auc_rectified, 20, 'filled', 'MarkerFaceAlpha', 0.5);
    xlabel('Amplitude');
    ylabel('AUC Rectified');
    title('Amplitude vs Fiber Recruitment');
    
    % Correlation analysis
    valid_idx = ~isnan(auc_rectified) & ~isnan(spike_amps);
    if sum(valid_idx) > 2
        r = corrcoef(spike_amps(valid_idx), auc_rectified(valid_idx));
        if numel(r) > 1
            hold on;
            text(0.05, 0.95, sprintf('r = %.3f', r(1,2)), 'Units', 'normalized', ...
                'FontSize', 10, 'FontWeight', 'bold');
            hold off;
        end
    end
    
    % AUC vs Half-width scatter
    subplot(3,4,11);
    valid_idx = ~isnan(half_widths) & ~isnan(auc_rectified);
    scatter(half_widths(valid_idx), auc_rectified(valid_idx), 20, 'filled', 'MarkerFaceAlpha', 0.5);
    xlabel('Half-Width (ms)');
    ylabel('AUC Rectified');
    title('Half-Width vs Fiber Recruitment');
    
    % Summary
    subplot(3,4,12);
    axis off;
    text(0.1, 0.95, 'SUMMARY', 'FontSize', 14, 'FontWeight', 'bold');
    text(0.1, 0.85, sprintf('Total Spikes: %d', n_spikes), 'FontSize', 10);
    text(0.1, 0.77, sprintf('Duration: %.2f s', total_time), 'FontSize', 10);
    text(0.1, 0.69, sprintf('Firing Rate: %.2f Hz', n_spikes/total_time), 'FontSize', 10);
    text(0.1, 0.61, sprintf('Mean Amplitude: %.1f', mean(spike_amps)), 'FontSize', 10);
    text(0.1, 0.53, sprintf('Mean Half-Width: %.2f ms', mean_hw), 'FontSize', 10);
    text(0.1, 0.45, sprintf('Mean ISI: %.2f ms', mean_isi), 'FontSize', 10);
    text(0.1, 0.37, sprintf('ISI CV: %.2f', cv_isi), 'FontSize', 10);
    text(0.1, 0.25, '--- AUC (Fiber Recruitment) ---', 'FontSize', 10, 'FontWeight', 'bold', 'Color', [0.9, 0.5, 0]);
    text(0.1, 0.17, sprintf('Mean AUC+: %.1f', nanmean(auc_pos)), 'FontSize', 10);
    text(0.1, 0.09, sprintf('Mean AUC-: %.1f', nanmean(auc_neg)), 'FontSize', 10);
    text(0.1, 0.01, sprintf('Mean AUC Total: %.1f', mean_auc_rect), 'FontSize', 10, 'FontWeight', 'bold');
    
    sgtitle('Vagus Nerve CAP Analysis (with AUC/Fiber Recruitment)');
    
    fprintf('\n===== RESULTS =====\n');
    fprintf('Spikes: %d\n', n_spikes);
    fprintf('Firing Rate: %.2f Hz\n', n_spikes/total_time);
    fprintf('Mean Amplitude: %.1f\n', mean(spike_amps));
    fprintf('Mean Half-Width: %.2f ms\n', mean_hw);
    fprintf('Mean ISI: %.2f ms\n', mean_isi);
    fprintf('--- AUC (Fiber Recruitment) ---\n');
    fprintf('Mean AUC Positive: %.1f\n', nanmean(auc_pos));
    fprintf('Mean AUC Negative: %.1f\n', nanmean(auc_neg));
    fprintf('Mean AUC Total (Rectified): %.1f\n', mean_auc_rect);
    fprintf('===================\n');
end

function export_callback(src, ~)
    fig = ancestor(src, 'figure');
    appdata = guidata(fig);
    
    if isempty(appdata.spike_locs)
        msgbox('No spikes to export.', 'Warning');
        return;
    end
    
    output_dir = uigetdir('.', 'Select output directory');
    if output_dir == 0
        return;
    end
    
    spike_locs = appdata.spike_locs;
    spike_amps = appdata.spike_amps;
    fs = appdata.fs;
    data = appdata.data;
    
    n_spikes = length(spike_locs);
    spike_times = spike_locs / fs;
    total_time = length(data) / fs;
    
    % Calculate all parameters
    half_widths = zeros(n_spikes, 1);
    auc_pos = zeros(n_spikes, 1);
    auc_neg = zeros(n_spikes, 1);
    auc_total = zeros(n_spikes, 1);
    auc_rectified = zeros(n_spikes, 1);
    
    spike_window = round(0.015 * fs);
    
    fprintf('Calculating parameters for export...\n');
    
    for i = 1:n_spikes
        idx = spike_locs(i);
        win_start = max(1, idx - spike_window);
        win_end = min(length(data), idx + spike_window);
        window = data(win_start:win_end);
        
        % Half-width
        local_idx = idx - win_start + 1;
        if local_idx > length(window) || local_idx < 1
            half_widths(i) = NaN;
        else
            peak_val = window(local_idx);
            half_val = peak_val / 2;
            
            pre_cross = find(window(1:local_idx) < half_val, 1, 'last');
            post_cross = find(window(local_idx:end) < half_val, 1, 'first');
            
            if ~isempty(pre_cross) && ~isempty(post_cross)
                half_widths(i) = ((local_idx - pre_cross) + post_cross) * 1000 / fs;
            else
                half_widths(i) = NaN;
            end
        end
        
        % AUC
        [auc_pos(i), auc_neg(i), auc_total(i), auc_rectified(i)] = ...
            calculate_spike_auc(data, idx, fs, 15);
    end
    
    % ISI
    if n_spikes > 1
        isi_ms = [NaN; diff(spike_times) * 1000];
        inst_freq = [NaN; 1000 ./ (diff(spike_times) * 1000)];
    else
        isi_ms = NaN;
        inst_freq = NaN;
    end
    
    % Save CSV with AUC columns
    T = table();
    T.SpikeNumber = (1:n_spikes)';
    T.Time_s = spike_times;
    T.Amplitude = spike_amps;
    T.HalfWidth_ms = half_widths;
    T.ISI_ms = isi_ms;
    T.InstFreq_Hz = inst_freq;
    T.AUC_Positive = auc_pos;
    T.AUC_Negative = auc_neg;
    T.AUC_Net = auc_total;
    T.AUC_Rectified = auc_rectified;  % Total absolute area - fiber recruitment
    
    writetable(T, fullfile(output_dir, 'spike_data.csv'));
    
    % Save summary
    fid = fopen(fullfile(output_dir, 'summary.txt'), 'w');
    fprintf(fid, 'VAGUS NERVE CAP ANALYSIS (v3 with AUC)\n');
    fprintf(fid, '======================================\n\n');
    fprintf(fid, 'File: %s\n', appdata.filepath);
    fprintf(fid, 'Total spikes: %d\n', n_spikes);
    fprintf(fid, 'Duration: %.2f s\n', total_time);
    fprintf(fid, 'Firing rate: %.2f Hz\n', n_spikes/total_time);
    fprintf(fid, 'Mean amplitude: %.1f\n', mean(spike_amps));
    fprintf(fid, 'Mean half-width: %.2f ms\n', nanmean(half_widths));
    if n_spikes > 1
        fprintf(fid, 'Mean ISI: %.2f ms\n', nanmean(isi_ms));
    end
    fprintf(fid, '\n--- AUC (Fiber Recruitment Indicators) ---\n');
    fprintf(fid, 'Mean AUC Positive: %.1f (amplitude*ms)\n', nanmean(auc_pos));
    fprintf(fid, 'Mean AUC Negative: %.1f (amplitude*ms)\n', nanmean(auc_neg));
    fprintf(fid, 'Mean AUC Net: %.1f (amplitude*ms)\n', nanmean(auc_total));
    fprintf(fid, 'Mean AUC Rectified (Total): %.1f (amplitude*ms)\n', nanmean(auc_rectified));
    fprintf(fid, '\nNote: AUC_Rectified represents total fiber recruitment\n');
    fprintf(fid, '      (sum of absolute positive and negative areas)\n');
    fclose(fid);
    
    % Save MAT
    spike_data.spike_locs = spike_locs;
    spike_data.spike_amps = spike_amps;
    spike_data.spike_times = spike_times;
    spike_data.half_widths = half_widths;
    spike_data.auc_positive = auc_pos;
    spike_data.auc_negative = auc_neg;
    spike_data.auc_net = auc_total;
    spike_data.auc_rectified = auc_rectified;
    spike_data.isi_ms = isi_ms;
    spike_data.inst_freq = inst_freq;
    spike_data.fs = fs;
    save(fullfile(output_dir, 'spike_data.mat'), 'spike_data');
    
    fprintf('Exported to: %s\n', output_dir);
    msgbox(sprintf('Results exported to:\n%s\n\nIncludes AUC analysis for fiber recruitment!', output_dir), 'Done');
end
