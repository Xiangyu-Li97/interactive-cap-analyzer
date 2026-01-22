function data_viewer_v2(filepath, fs, artifact_time)
% DATA_VIEWER_V2 - High-precision interactive visualization
%
% Usage:
%   data_viewer_v2(filepath, fs, artifact_time)
%
% Example:
%   data_viewer_v2('XXX2026-01-20-02mod+4-X30.tme', 20000, 3)

%% Read data
fprintf('Reading file: %s\n', filepath);
fid = fopen(filepath, 'rb');
file_data = fread(fid, inf, 'uint8');
fclose(fid);

data_bytes = file_data(4097:end);
if mod(length(data_bytes), 2) ~= 0
    data_bytes = data_bytes(1:end-1);
end
data_raw = double(typecast(uint8(data_bytes), 'int16'));

%% Remove artifact and baseline correction
artifact_samples = artifact_time * fs;
data = data_raw(artifact_samples+1:end);
data = data - median(data);

total_time = length(data) / fs;
time = (0:length(data)-1) / fs;

fprintf('Data loaded!\n');
fprintf('Sampling rate: %d Hz\n', fs);
fprintf('Duration: %.2f s\n', total_time);
fprintf('Sample interval: %.3f ms\n', 1000/fs);

%% Create figure
fig = figure('Name', 'Data Viewer V2 - High Precision', ...
    'Position', [50, 50, 1500, 900], ...
    'NumberTitle', 'off');

% Main axes
ax_main = axes('Parent', fig, 'Position', [0.06, 0.38, 0.92, 0.55]);

% Overview axes
ax_overview = axes('Parent', fig, 'Position', [0.06, 0.06, 0.92, 0.18]);

%% Initial parameters
window_duration = 0.1; % 100 ms default for detail view
current_start = 0;
y_scale = 2000;
show_points = true; % Show individual data points

%% Plot overview
axes(ax_overview);
plot(time(1:100:end), data(1:100:end), 'b-', 'LineWidth', 0.5);
xlabel('Time (s)');
ylabel('Amp');
title('Full Data Overview (click to navigate)');
xlim([0, total_time]);
hold on;
h_rect = patch([0, window_duration, window_duration, 0], ...
    [-1e6, -1e6, 1e6, 1e6], ...
    'r', 'FaceAlpha', 0.3, 'EdgeColor', 'r', 'LineWidth', 2);
hold off;

%% Plot main view
axes(ax_main);
update_main_plot();

%% UI Controls - Row 1 (Navigation)
row1_y = 270;

uicontrol('Style', 'pushbutton', 'String', '|<', ...
    'Position', [50, row1_y, 40, 30], 'Callback', @btn_start_callback, ...
    'TooltipString', 'Go to start');
uicontrol('Style', 'pushbutton', 'String', '<<', ...
    'Position', [95, row1_y, 40, 30], 'Callback', @btn_prev_callback, ...
    'TooltipString', 'Previous window');
uicontrol('Style', 'pushbutton', 'String', '<', ...
    'Position', [140, row1_y, 40, 30], 'Callback', @btn_prev_small_callback, ...
    'TooltipString', 'Step back 10%');
uicontrol('Style', 'pushbutton', 'String', '>', ...
    'Position', [185, row1_y, 40, 30], 'Callback', @btn_next_small_callback, ...
    'TooltipString', 'Step forward 10%');
uicontrol('Style', 'pushbutton', 'String', '>>', ...
    'Position', [230, row1_y, 40, 30], 'Callback', @btn_next_callback, ...
    'TooltipString', 'Next window');
uicontrol('Style', 'pushbutton', 'String', '>|', ...
    'Position', [275, row1_y, 40, 30], 'Callback', @btn_end_callback, ...
    'TooltipString', 'Go to end');

% Time presets - more fine options
uicontrol('Style', 'text', 'String', 'Time:', ...
    'Position', [340, row1_y+5, 40, 20], 'HorizontalAlignment', 'left');
uicontrol('Style', 'pushbutton', 'String', '10ms', ...
    'Position', [380, row1_y, 45, 30], 'Callback', @(~,~) set_window(0.01));
uicontrol('Style', 'pushbutton', 'String', '50ms', ...
    'Position', [430, row1_y, 45, 30], 'Callback', @(~,~) set_window(0.05));
uicontrol('Style', 'pushbutton', 'String', '100ms', ...
    'Position', [480, row1_y, 50, 30], 'Callback', @(~,~) set_window(0.1));
uicontrol('Style', 'pushbutton', 'String', '500ms', ...
    'Position', [535, row1_y, 50, 30], 'Callback', @(~,~) set_window(0.5));
uicontrol('Style', 'pushbutton', 'String', '1s', ...
    'Position', [590, row1_y, 35, 30], 'Callback', @(~,~) set_window(1));
uicontrol('Style', 'pushbutton', 'String', '5s', ...
    'Position', [630, row1_y, 35, 30], 'Callback', @(~,~) set_window(5));
uicontrol('Style', 'pushbutton', 'String', '10s', ...
    'Position', [670, row1_y, 35, 30], 'Callback', @(~,~) set_window(10));
uicontrol('Style', 'pushbutton', 'String', '30s', ...
    'Position', [710, row1_y, 35, 30], 'Callback', @(~,~) set_window(30));

% Y scale presets
uicontrol('Style', 'text', 'String', 'Y:', ...
    'Position', [770, row1_y+5, 20, 20], 'HorizontalAlignment', 'left');
uicontrol('Style', 'pushbutton', 'String', '50', ...
    'Position', [790, row1_y, 35, 30], 'Callback', @(~,~) set_yscale(50));
uicontrol('Style', 'pushbutton', 'String', '100', ...
    'Position', [830, row1_y, 40, 30], 'Callback', @(~,~) set_yscale(100));
uicontrol('Style', 'pushbutton', 'String', '200', ...
    'Position', [875, row1_y, 40, 30], 'Callback', @(~,~) set_yscale(200));
uicontrol('Style', 'pushbutton', 'String', '500', ...
    'Position', [920, row1_y, 40, 30], 'Callback', @(~,~) set_yscale(500));
uicontrol('Style', 'pushbutton', 'String', '1k', ...
    'Position', [965, row1_y, 35, 30], 'Callback', @(~,~) set_yscale(1000));
uicontrol('Style', 'pushbutton', 'String', '2k', ...
    'Position', [1005, row1_y, 35, 30], 'Callback', @(~,~) set_yscale(2000));
uicontrol('Style', 'pushbutton', 'String', '5k', ...
    'Position', [1045, row1_y, 35, 30], 'Callback', @(~,~) set_yscale(5000));
uicontrol('Style', 'pushbutton', 'String', '10k', ...
    'Position', [1085, row1_y, 40, 30], 'Callback', @(~,~) set_yscale(10000));
uicontrol('Style', 'pushbutton', 'String', 'Auto', ...
    'Position', [1130, row1_y, 45, 30], 'Callback', @btn_auto_yscale);

% Show points checkbox
h_checkbox = uicontrol('Style', 'checkbox', 'String', 'Show Points', ...
    'Position', [1190, row1_y, 100, 30], 'Value', 1, ...
    'Callback', @checkbox_callback);

%% UI Controls - Row 2 (Sliders)
row2_y = 230;

% Time window slider
uicontrol('Style', 'text', 'String', 'Window:', ...
    'Position', [50, row2_y, 50, 20], 'HorizontalAlignment', 'left');
slider_window = uicontrol('Style', 'slider', ...
    'Position', [100, row2_y, 180, 20], ...
    'Min', 0.005, 'Max', 60, 'Value', window_duration, ...
    'Callback', @slider_window_callback);
text_window = uicontrol('Style', 'text', ...
    'String', sprintf('%.3f s (%.1f ms)', window_duration, window_duration*1000), ...
    'Position', [285, row2_y, 100, 20], 'HorizontalAlignment', 'left');

% Y scale slider
uicontrol('Style', 'text', 'String', 'Y Scale:', ...
    'Position', [400, row2_y, 50, 20], 'HorizontalAlignment', 'left');
slider_yscale = uicontrol('Style', 'slider', ...
    'Position', [450, row2_y, 180, 20], ...
    'Min', 10, 'Max', 50000, 'Value', y_scale, ...
    'Callback', @slider_yscale_callback);
text_yscale = uicontrol('Style', 'text', 'String', sprintf('%.0f', y_scale), ...
    'Position', [635, row2_y, 60, 20], 'HorizontalAlignment', 'left');

% Start time slider
uicontrol('Style', 'text', 'String', 'Position:', ...
    'Position', [710, row2_y, 50, 20], 'HorizontalAlignment', 'left');
slider_start = uicontrol('Style', 'slider', ...
    'Position', [760, row2_y, 350, 20], ...
    'Min', 0, 'Max', max(0.001, total_time - window_duration), 'Value', 0, ...
    'Callback', @slider_start_callback);
text_start = uicontrol('Style', 'text', 'String', '0.000 s', ...
    'Position', [1115, row2_y, 80, 20], 'HorizontalAlignment', 'left');

% Statistics display
uicontrol('Style', 'text', 'String', '', ...
    'Position', [1210, row2_y-10, 150, 80], 'Tag', 'stats_text', ...
    'HorizontalAlignment', 'left', 'FontSize', 9, ...
    'BackgroundColor', [0.95, 0.95, 0.95]);

% Go to specific time
uicontrol('Style', 'text', 'String', 'Go to (s):', ...
    'Position', [50, row2_y-30, 55, 20], 'HorizontalAlignment', 'left');
h_goto = uicontrol('Style', 'edit', 'String', '0', ...
    'Position', [105, row2_y-30, 80, 25]);
uicontrol('Style', 'pushbutton', 'String', 'Go', ...
    'Position', [190, row2_y-30, 40, 25], 'Callback', @btn_goto_callback);

% Click on overview to navigate
set(ax_overview, 'ButtonDownFcn', @overview_click);

%% Nested functions

    function update_main_plot()
        axes(ax_main);
        cla;
        
        start_sample = max(1, round(current_start * fs) + 1);
        end_sample = min(length(data), round((current_start + window_duration) * fs));
        
        if end_sample <= start_sample
            return;
        end
        
        t_segment = time(start_sample:end_sample);
        d_segment = data(start_sample:end_sample);
        n_points = length(d_segment);
        
        % Always plot all points for precision
        if show_points && n_points <= 2000
            % Show individual points with markers
            plot(t_segment, d_segment, 'b.-', 'LineWidth', 0.8, 'MarkerSize', 4);
        elseif show_points && n_points <= 10000
            % Show line with small markers
            plot(t_segment, d_segment, 'b.-', 'LineWidth', 0.5, 'MarkerSize', 2);
        else
            % Just line for many points
            plot(t_segment, d_segment, 'b-', 'LineWidth', 0.5);
        end
        
        hold on;
        % Add zero line
        yline(0, 'k--', 'LineWidth', 0.5, 'Alpha', 0.5);
        
        % Add threshold reference lines
        yline(y_scale * 0.5, 'r:', 'LineWidth', 0.5, 'Alpha', 0.3);
        yline(-y_scale * 0.5, 'r:', 'LineWidth', 0.5, 'Alpha', 0.3);
        hold off;
        
        xlim([current_start, current_start + window_duration]);
        ylim([-y_scale, y_scale]);
        xlabel('Time (s)');
        ylabel('Amplitude');
        
        % Detailed title
        title(sprintf('Time: %.4f - %.4f s  |  Points: %d  |  Sample interval: %.3f ms', ...
            current_start, current_start + window_duration, n_points, 1000/fs));
        grid on;
        
        % Update rectangle in overview
        set(h_rect, 'XData', [current_start, current_start + window_duration, ...
            current_start + window_duration, current_start]);
        
        % Update statistics
        segment_std = std(d_segment);
        segment_max = max(d_segment);
        segment_min = min(d_segment);
        segment_pp = segment_max - segment_min;
        stats_str = sprintf('Points: %d\nSTD: %.1f\nMax: %.1f\nMin: %.1f\nP-P: %.1f', ...
            n_points, segment_std, segment_max, segment_min, segment_pp);
        h_stats = findobj(fig, 'Tag', 'stats_text');
        set(h_stats, 'String', stats_str);
    end

    function slider_window_callback(src, ~)
        window_duration = get(src, 'Value');
        set(text_window, 'String', sprintf('%.3f s (%.1f ms)', window_duration, window_duration*1000));
        
        new_max = max(0.001, total_time - window_duration);
        set(slider_start, 'Max', new_max);
        if current_start > new_max
            current_start = new_max;
            set(slider_start, 'Value', current_start);
        end
        update_main_plot();
    end

    function slider_yscale_callback(src, ~)
        y_scale = get(src, 'Value');
        set(text_yscale, 'String', sprintf('%.0f', y_scale));
        update_main_plot();
    end

    function slider_start_callback(src, ~)
        current_start = get(src, 'Value');
        set(text_start, 'String', sprintf('%.3f s', current_start));
        update_main_plot();
    end

    function btn_start_callback(~, ~)
        current_start = 0;
        set(slider_start, 'Value', current_start);
        set(text_start, 'String', sprintf('%.3f s', current_start));
        update_main_plot();
    end

    function btn_end_callback(~, ~)
        current_start = max(0, total_time - window_duration);
        set(slider_start, 'Value', current_start);
        set(text_start, 'String', sprintf('%.3f s', current_start));
        update_main_plot();
    end

    function btn_prev_callback(~, ~)
        current_start = max(0, current_start - window_duration);
        set(slider_start, 'Value', current_start);
        set(text_start, 'String', sprintf('%.3f s', current_start));
        update_main_plot();
    end

    function btn_prev_small_callback(~, ~)
        current_start = max(0, current_start - window_duration * 0.1);
        set(slider_start, 'Value', current_start);
        set(text_start, 'String', sprintf('%.3f s', current_start));
        update_main_plot();
    end

    function btn_next_small_callback(~, ~)
        max_start = total_time - window_duration;
        current_start = min(max_start, current_start + window_duration * 0.1);
        set(slider_start, 'Value', current_start);
        set(text_start, 'String', sprintf('%.3f s', current_start));
        update_main_plot();
    end

    function btn_next_callback(~, ~)
        max_start = total_time - window_duration;
        current_start = min(max_start, current_start + window_duration);
        set(slider_start, 'Value', current_start);
        set(text_start, 'String', sprintf('%.3f s', current_start));
        update_main_plot();
    end

    function set_yscale(val)
        y_scale = val;
        set(slider_yscale, 'Value', min(val, get(slider_yscale, 'Max')));
        set(text_yscale, 'String', sprintf('%.0f', y_scale));
        update_main_plot();
    end

    function btn_auto_yscale(~, ~)
        start_sample = max(1, round(current_start * fs) + 1);
        end_sample = min(length(data), round((current_start + window_duration) * fs));
        d_segment = data(start_sample:end_sample);
        y_scale = max(abs(d_segment)) * 1.2;
        if y_scale < 10
            y_scale = 10;
        end
        set(slider_yscale, 'Value', min(y_scale, get(slider_yscale, 'Max')));
        set(text_yscale, 'String', sprintf('%.0f', y_scale));
        update_main_plot();
    end

    function set_window(val)
        window_duration = min(val, total_time);
        set(slider_window, 'Value', max(get(slider_window, 'Min'), ...
            min(window_duration, get(slider_window, 'Max'))));
        set(text_window, 'String', sprintf('%.3f s (%.1f ms)', window_duration, window_duration*1000));
        
        new_max = max(0.001, total_time - window_duration);
        set(slider_start, 'Max', new_max);
        if current_start > new_max
            current_start = new_max;
            set(slider_start, 'Value', current_start);
        end
        update_main_plot();
    end

    function overview_click(~, ~)
        pt = get(ax_overview, 'CurrentPoint');
        click_time = pt(1, 1);
        current_start = max(0, min(total_time - window_duration, click_time - window_duration/2));
        set(slider_start, 'Value', current_start);
        set(text_start, 'String', sprintf('%.3f s', current_start));
        update_main_plot();
    end

    function checkbox_callback(src, ~)
        show_points = get(src, 'Value');
        update_main_plot();
    end

    function btn_goto_callback(~, ~)
        goto_time = str2double(get(h_goto, 'String'));
        if ~isnan(goto_time) && goto_time >= 0 && goto_time < total_time
            current_start = max(0, min(total_time - window_duration, goto_time));
            set(slider_start, 'Value', current_start);
            set(text_start, 'String', sprintf('%.3f s', current_start));
            update_main_plot();
        end
    end

end
