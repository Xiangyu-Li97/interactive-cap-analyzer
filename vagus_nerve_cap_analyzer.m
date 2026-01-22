function result = vagus_nerve_cap_analyzer(filepath, fs, artifact_time, output_dir)
% VAGUS_NERVE_CAP_ANALYZER - Professional analysis of vagus nerve compound action potentials
%
% Designed for extracellular bipolar recordings from vagus nerve
% Detects triphasic waveforms characteristic of nerve compound action potentials
%
% Usage:
%   result = vagus_nerve_cap_analyzer(filepath, fs, artifact_time, output_dir)
%
% Inputs:
%   filepath      - Path to .tme file
%   fs            - Sampling rate in Hz (e.g., 20000)
%   artifact_time - Seconds to remove from beginning (e.g., 3)
%   output_dir    - Directory to save results
%
% Example:
%   result = vagus_nerve_cap_analyzer('data.tme', 20000, 3, './results')
%
% Analysis includes:
%   - Spike detection with triphasic waveform validation
%   - Firing frequency analysis
%   - Spike duration (half-width) analysis
%   - Inter-spike interval (ISI) analysis
%   - Waveform morphology analysis
%   - Export to CSV and visualization

%% ==================== PARAMETERS ====================
% These can be adjusted based on your data characteristics

% Spike detection parameters
params.min_amplitude = 150;           % Minimum peak amplitude (adjust based on your data)
params.min_spike_interval_ms = 5;     % Minimum interval between spikes (ms)
params.spike_window_ms = 15;          % Window around peak for waveform extraction (ms)

% Triphasic validation parameters
params.min_half_width_ms = 1;         % Minimum half-width (ms) - action potential criterion
params.max_half_width_ms = 15;        % Maximum half-width (ms)
params.min_duration_ms = 3;           % Minimum total duration (ms)
params.max_duration_ms = 30;          % Maximum total duration (ms)
params.triphasic_ratio = 0.3;         % Minimum ratio of negative deflection to peak

% Noise estimation
params.noise_percentile = 50;         % Percentile for noise estimation (MAD-based)

%% ==================== INITIALIZATION ====================
if ~exist(output_dir, 'dir')
    mkdir(output_dir);
end

fprintf('============================================\n');
fprintf('  VAGUS NERVE CAP ANALYZER\n');
fprintf('  Bipolar Recording Analysis Tool\n');
fprintf('============================================\n\n');

%% ==================== DATA LOADING ====================
fprintf('[1/6] Loading data...\n');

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

% Baseline correction using median (robust to outliers)
data = data - median(data);

total_time = length(data) / fs;
time = (0:length(data)-1) / fs;

fprintf('       File: %s\n', filepath);
fprintf('       Sampling rate: %d Hz\n', fs);
fprintf('       Duration: %.2f s (%.2f min)\n', total_time, total_time/60);
fprintf('       Data points: %d\n', length(data));

%% ==================== NOISE ESTIMATION ====================
fprintf('[2/6] Estimating noise level...\n');

% Use Median Absolute Deviation (MAD) - more robust than STD
noise_mad = median(abs(data - median(data)));
noise_level = noise_mad * 1.4826;  % Scale factor for normal distribution

% Also compute RMS noise from quiet periods
sorted_data = sort(abs(data));
quiet_data = sorted_data(1:round(length(sorted_data)*0.5));
noise_rms = sqrt(mean(quiet_data.^2));

fprintf('       MAD-based noise: %.2f\n', noise_level);
fprintf('       RMS noise (quiet): %.2f\n', noise_rms);
fprintf('       Signal range: %.1f to %.1f\n', min(data), max(data));

% Adaptive threshold
adaptive_threshold = max(params.min_amplitude, noise_level * 3);
fprintf('       Detection threshold: %.2f\n', adaptive_threshold);

%% ==================== SPIKE DETECTION ====================
fprintf('[3/6] Detecting spikes...\n');

% Convert parameters to samples
spike_window_samples = round(params.spike_window_ms * fs / 1000);
min_interval_samples = round(params.min_spike_interval_ms * fs / 1000);

% Find positive peaks
[pos_peaks, pos_locs] = findpeaks(data, ...
    'MinPeakHeight', adaptive_threshold, ...
    'MinPeakDistance', min_interval_samples, ...
    'MinPeakProminence', adaptive_threshold * 0.5);

fprintf('       Found %d candidate peaks\n', length(pos_locs));

%% ==================== TRIPHASIC VALIDATION ====================
fprintf('[4/6] Validating triphasic waveforms...\n');

valid_indices = [];
spike_waveforms = {};
spike_params = struct();
spike_params.time = [];
spike_params.amplitude = [];
spike_params.half_width = [];
spike_params.duration = [];
spike_params.rise_time = [];
spike_params.decay_time = [];
spike_params.pre_negative = [];
spike_params.post_negative = [];
spike_params.symmetry = [];

for i = 1:length(pos_locs)
    idx = pos_locs(i);
    peak_amp = pos_peaks(i);
    
    % Extract window around peak
    win_start = max(1, idx - spike_window_samples);
    win_end = min(length(data), idx + spike_window_samples);
    
    if win_end - win_start < spike_window_samples
        continue;
    end
    
    window = data(win_start:win_end);
    local_peak_idx = idx - win_start + 1;
    
    % Analyze pre-peak and post-peak regions
    pre_window = window(1:local_peak_idx);
    post_window = window(local_peak_idx:end);
    
    % Find negative deflections
    [pre_min_val, pre_min_idx] = min(pre_window);
    [post_min_val, post_min_idx] = min(post_window);
    
    % Calculate triphasic characteristics
    pre_deflection = peak_amp - pre_min_val;
    post_deflection = peak_amp - post_min_val;
    
    % Check for triphasic pattern
    has_pre_neg = pre_deflection > peak_amp * params.triphasic_ratio;
    has_post_neg = post_deflection > peak_amp * params.triphasic_ratio;
    
    if ~(has_pre_neg || has_post_neg)
        continue;  % Not a valid triphasic waveform
    end
    
    % Calculate half-width
    half_height = peak_amp / 2;
    
    % Find rise crossing
    rise_cross_idx = find(pre_window < half_height, 1, 'last');
    if isempty(rise_cross_idx)
        rise_cross_idx = 1;
    end
    
    % Find decay crossing
    decay_cross_idx = find(post_window < half_height, 1, 'first');
    if isempty(decay_cross_idx)
        decay_cross_idx = length(post_window);
    end
    
    half_width_samples = (local_peak_idx - rise_cross_idx) + decay_cross_idx;
    half_width_ms = half_width_samples * 1000 / fs;
    
    % Calculate total duration (from first to last significant deflection)
    if has_pre_neg && has_post_neg
        duration_samples = (local_peak_idx + post_min_idx - 1) - pre_min_idx;
    elseif has_pre_neg
        duration_samples = (local_peak_idx - pre_min_idx) * 2;
    else
        duration_samples = post_min_idx * 2;
    end
    duration_ms = duration_samples * 1000 / fs;
    
    % Calculate rise and decay times (10% to 90%)
    h10 = peak_amp * 0.1;
    h90 = peak_amp * 0.9;
    
    rise_10_idx = find(pre_window < h10, 1, 'last');
    rise_90_idx = find(pre_window < h90, 1, 'last');
    if ~isempty(rise_10_idx) && ~isempty(rise_90_idx)
        rise_time_ms = (rise_90_idx - rise_10_idx) * 1000 / fs;
    else
        rise_time_ms = NaN;
    end
    
    decay_90_idx = find(post_window < h90, 1, 'first');
    decay_10_idx = find(post_window < h10, 1, 'first');
    if ~isempty(decay_90_idx) && ~isempty(decay_10_idx)
        decay_time_ms = (decay_10_idx - decay_90_idx) * 1000 / fs;
    else
        decay_time_ms = NaN;
    end
    
    % Calculate symmetry (ratio of rise to decay time)
    if ~isnan(rise_time_ms) && ~isnan(decay_time_ms) && decay_time_ms > 0
        symmetry = rise_time_ms / decay_time_ms;
    else
        symmetry = NaN;
    end
    
    % Validate duration criteria
    if half_width_ms < params.min_half_width_ms || half_width_ms > params.max_half_width_ms
        continue;
    end
    if duration_ms < params.min_duration_ms || duration_ms > params.max_duration_ms
        continue;
    end
    
    % Valid spike - store parameters
    valid_indices = [valid_indices; idx];
    spike_waveforms{end+1} = window;
    
    spike_params.time = [spike_params.time; idx/fs];
    spike_params.amplitude = [spike_params.amplitude; peak_amp];
    spike_params.half_width = [spike_params.half_width; half_width_ms];
    spike_params.duration = [spike_params.duration; duration_ms];
    spike_params.rise_time = [spike_params.rise_time; rise_time_ms];
    spike_params.decay_time = [spike_params.decay_time; decay_time_ms];
    spike_params.pre_negative = [spike_params.pre_negative; pre_min_val];
    spike_params.post_negative = [spike_params.post_negative; post_min_val];
    spike_params.symmetry = [spike_params.symmetry; symmetry];
end

n_spikes = length(valid_indices);
fprintf('       Validated %d triphasic spikes\n', n_spikes);

%% ==================== FREQUENCY ANALYSIS ====================
fprintf('[5/6] Analyzing firing frequency...\n');

if n_spikes > 1
    % Inter-spike intervals
    isi_ms = diff(spike_params.time) * 1000;
    
    % Instantaneous frequency
    inst_freq = 1000 ./ isi_ms;
    
    % Mean firing rate
    mean_firing_rate = n_spikes / total_time;
    
    % Binned firing rate (1-second bins)
    bin_size = 1;
    n_bins = ceil(total_time / bin_size);
    binned_rate = zeros(n_bins, 1);
    for i = 1:n_bins
        bin_start = (i-1) * bin_size;
        bin_end = i * bin_size;
        binned_rate(i) = sum(spike_params.time >= bin_start & spike_params.time < bin_end);
    end
    
    % ISI statistics
    mean_isi = mean(isi_ms);
    std_isi = std(isi_ms);
    cv_isi = std_isi / mean_isi;  % Coefficient of variation
    
    fprintf('       Mean firing rate: %.2f Hz\n', mean_firing_rate);
    fprintf('       Mean ISI: %.2f ms (CV: %.2f)\n', mean_isi, cv_isi);
else
    isi_ms = [];
    inst_freq = [];
    mean_firing_rate = n_spikes / total_time;
    binned_rate = [];
    mean_isi = NaN;
    std_isi = NaN;
    cv_isi = NaN;
end

%% ==================== STORE RESULTS ====================
result = struct();
result.n_spikes = n_spikes;
result.spike_indices = valid_indices;
result.spike_waveforms = spike_waveforms;
result.spike_params = spike_params;
result.isi_ms = isi_ms;
result.inst_freq = inst_freq;
result.binned_rate = binned_rate;

% Summary statistics
result.summary.mean_firing_rate = mean_firing_rate;
result.summary.mean_amplitude = mean(spike_params.amplitude);
result.summary.std_amplitude = std(spike_params.amplitude);
result.summary.mean_half_width = mean(spike_params.half_width);
result.summary.std_half_width = std(spike_params.half_width);
result.summary.mean_duration = mean(spike_params.duration);
result.summary.std_duration = std(spike_params.duration);
result.summary.mean_isi = mean_isi;
result.summary.std_isi = std_isi;
result.summary.cv_isi = cv_isi;
result.summary.mean_rise_time = nanmean(spike_params.rise_time);
result.summary.mean_decay_time = nanmean(spike_params.decay_time);

% Raw data reference
result.data = data;
result.fs = fs;
result.time = time;
result.noise_level = noise_level;
result.threshold = adaptive_threshold;
result.params = params;

%% ==================== PRINT SUMMARY ====================
fprintf('\n');
fprintf('============================================\n');
fprintf('           ANALYSIS SUMMARY\n');
fprintf('============================================\n');
fprintf('Recording Information:\n');
fprintf('  Duration:              %.2f s (%.2f min)\n', total_time, total_time/60);
fprintf('  Sampling rate:         %d Hz\n', fs);
fprintf('  Noise level (MAD):     %.2f\n', noise_level);
fprintf('  Detection threshold:   %.2f\n', adaptive_threshold);
fprintf('\n');
fprintf('Spike Detection:\n');
fprintf('  Total spikes:          %d\n', n_spikes);
fprintf('  Mean firing rate:      %.2f Hz\n', mean_firing_rate);
fprintf('\n');
fprintf('Spike Amplitude:\n');
fprintf('  Mean:                  %.1f +/- %.1f\n', result.summary.mean_amplitude, result.summary.std_amplitude);
fprintf('  Range:                 %.1f - %.1f\n', min(spike_params.amplitude), max(spike_params.amplitude));
fprintf('\n');
fprintf('Spike Duration (Half-Width):\n');
fprintf('  Mean:                  %.2f +/- %.2f ms\n', result.summary.mean_half_width, result.summary.std_half_width);
fprintf('  Range:                 %.2f - %.2f ms\n', min(spike_params.half_width), max(spike_params.half_width));
fprintf('\n');
fprintf('Spike Duration (Full):\n');
fprintf('  Mean:                  %.2f +/- %.2f ms\n', result.summary.mean_duration, result.summary.std_duration);
fprintf('\n');
fprintf('Inter-Spike Interval:\n');
fprintf('  Mean ISI:              %.2f +/- %.2f ms\n', mean_isi, std_isi);
fprintf('  CV (regularity):       %.2f\n', cv_isi);
fprintf('\n');
fprintf('Rise/Decay Times:\n');
fprintf('  Mean rise time:        %.2f ms\n', result.summary.mean_rise_time);
fprintf('  Mean decay time:       %.2f ms\n', result.summary.mean_decay_time);
fprintf('============================================\n');

%% ==================== VISUALIZATION ====================
fprintf('[6/6] Generating visualizations...\n');

% Figure 1: Overview
fig1 = figure('Position', [50, 50, 1600, 900], 'Name', 'CAP Analysis Overview');

% 1.1 Full signal with detected spikes
subplot(3,2,1);
plot(time(1:10:end), data(1:10:end), 'b-', 'LineWidth', 0.3);
hold on;
if n_spikes > 0
    scatter(spike_params.time, spike_params.amplitude, 15, 'r', 'filled');
end
yline(adaptive_threshold, 'g--', 'LineWidth', 1);
yline(-adaptive_threshold, 'g--', 'LineWidth', 1);
xlabel('Time (s)');
ylabel('Amplitude');
title(sprintf('Full Recording with Detected CAPs (n=%d)', n_spikes));
legend('Signal', 'Detected CAPs', 'Threshold', 'Location', 'best');
hold off;

% 1.2 Zoomed segment
subplot(3,2,2);
if n_spikes > 0
    center_time = spike_params.time(min(10, n_spikes));
else
    center_time = 10;
end
seg_start = max(0, center_time - 0.25);
seg_end = min(total_time, center_time + 0.25);
seg_idx = time >= seg_start & time <= seg_end;
plot(time(seg_idx), data(seg_idx), 'b-', 'LineWidth', 0.8);
hold on;
spikes_in_seg = spike_params.time >= seg_start & spike_params.time <= seg_end;
if any(spikes_in_seg)
    scatter(spike_params.time(spikes_in_seg), spike_params.amplitude(spikes_in_seg), 50, 'r', 'filled');
end
yline(adaptive_threshold, 'g--', 'LineWidth', 1);
xlabel('Time (s)');
ylabel('Amplitude');
title('500ms Segment (Detail View)');
hold off;

% 1.3 Firing rate over time
subplot(3,2,3);
if ~isempty(binned_rate)
    bar((0:length(binned_rate)-1) + 0.5, binned_rate, 1, 'FaceColor', [0.3, 0.5, 0.8]);
    hold on;
    yline(mean_firing_rate, 'r--', 'LineWidth', 2);
    hold off;
    xlabel('Time (s)');
    ylabel('Spikes/s');
    title(sprintf('Firing Rate Over Time (Mean: %.2f Hz)', mean_firing_rate));
end

% 1.4 ISI distribution
subplot(3,2,4);
if ~isempty(isi_ms)
    isi_plot = isi_ms(isi_ms < prctile(isi_ms, 99));
    histogram(isi_plot, 50, 'FaceColor', [0.3, 0.8, 0.5], 'EdgeColor', 'none');
    hold on;
    xline(mean_isi, 'r--', 'LineWidth', 2);
    hold off;
    xlabel('ISI (ms)');
    ylabel('Count');
    title(sprintf('ISI Distribution (Mean: %.2f ms, CV: %.2f)', mean_isi, cv_isi));
end

% 1.5 Half-width distribution
subplot(3,2,5);
if n_spikes > 0
    histogram(spike_params.half_width, 30, 'FaceColor', [1, 0.5, 0.3], 'EdgeColor', 'none');
    hold on;
    xline(result.summary.mean_half_width, 'r--', 'LineWidth', 2);
    hold off;
    xlabel('Half-Width (ms)');
    ylabel('Count');
    title(sprintf('Half-Width Distribution (Mean: %.2f ms)', result.summary.mean_half_width));
end

% 1.6 Amplitude distribution
subplot(3,2,6);
if n_spikes > 0
    histogram(spike_params.amplitude, 30, 'FaceColor', [0.5, 0.3, 0.8], 'EdgeColor', 'none');
    hold on;
    xline(result.summary.mean_amplitude, 'r--', 'LineWidth', 2);
    hold off;
    xlabel('Amplitude');
    ylabel('Count');
    title(sprintf('Amplitude Distribution (Mean: %.1f)', result.summary.mean_amplitude));
end

sgtitle('Vagus Nerve CAP Analysis - Overview');
saveas(fig1, fullfile(output_dir, 'cap_overview.png'));
saveas(fig1, fullfile(output_dir, 'cap_overview.fig'));

% Figure 2: Waveform Analysis
if n_spikes > 0
    fig2 = figure('Position', [100, 100, 1400, 800], 'Name', 'Waveform Analysis');
    
    % 2.1 All waveforms overlaid
    subplot(2,2,1);
    hold on;
    t_wf = linspace(-params.spike_window_ms, params.spike_window_ms, 2*spike_window_samples+1);
    
    % Collect and align waveforms
    target_len = 2*spike_window_samples + 1;
    all_wf = NaN(n_spikes, target_len);
    
    for i = 1:min(n_spikes, 500)
        wf = spike_waveforms{i};
        if length(wf) == target_len
            all_wf(i, :) = wf;
            plot(t_wf, wf, 'b-', 'LineWidth', 0.3, 'Color', [0.3, 0.5, 0.8, 0.15]);
        end
    end
    
    % Mean waveform
    mean_wf = nanmean(all_wf, 1);
    plot(t_wf, mean_wf, 'r-', 'LineWidth', 2.5);
    xline(0, 'k--', 'LineWidth', 0.5);
    yline(0, 'k--', 'LineWidth', 0.5);
    xlabel('Time (ms)');
    ylabel('Amplitude');
    title(sprintf('All CAP Waveforms Overlaid (n=%d)', min(n_spikes, 500)));
    hold off;
    
    % 2.2 Mean waveform with SD
    subplot(2,2,2);
    std_wf = nanstd(all_wf, 0, 1);
    fill([t_wf, fliplr(t_wf)], [mean_wf + std_wf, fliplr(mean_wf - std_wf)], ...
        [0.8, 0.8, 1], 'EdgeColor', 'none', 'FaceAlpha', 0.7);
    hold on;
    plot(t_wf, mean_wf, 'b-', 'LineWidth', 2);
    xline(0, 'k--', 'LineWidth', 0.5);
    yline(0, 'k--', 'LineWidth', 0.5);
    
    % Mark half-width
    half_amp = max(mean_wf) / 2;
    yline(half_amp, 'r:', 'LineWidth', 1);
    
    xlabel('Time (ms)');
    ylabel('Amplitude');
    title('Mean Waveform with Standard Deviation');
    legend('SD', 'Mean', 'Location', 'best');
    hold off;
    
    % 2.3 Waveform heatmap
    subplot(2,2,3);
    valid_wf = all_wf(~any(isnan(all_wf), 2), :);
    if size(valid_wf, 1) > 1
        imagesc(t_wf, 1:size(valid_wf, 1), valid_wf);
        colormap(jet);
        colorbar;
        xlabel('Time (ms)');
        ylabel('Spike #');
        title('Waveform Heatmap');
    end
    
    % 2.4 Duration vs Amplitude scatter
    subplot(2,2,4);
    scatter(spike_params.half_width, spike_params.amplitude, 20, spike_params.time, 'filled');
    colormap(gca, 'parula');
    cb = colorbar;
    cb.Label.String = 'Time (s)';
    xlabel('Half-Width (ms)');
    ylabel('Amplitude');
    title('Duration vs Amplitude (colored by time)');
    
    sgtitle('Vagus Nerve CAP - Waveform Analysis');
    saveas(fig2, fullfile(output_dir, 'cap_waveforms.png'));
    saveas(fig2, fullfile(output_dir, 'cap_waveforms.fig'));
end

% Figure 3: Individual Spikes Gallery
if n_spikes > 0
    fig3 = figure('Position', [150, 150, 1600, 900], 'Name', 'Individual CAPs');
    
    n_show = min(100, n_spikes);
    n_cols = 10;
    n_rows = ceil(n_show / n_cols);
    
    for i = 1:n_show
        subplot(n_rows, n_cols, i);
        wf = spike_waveforms{i};
        t_local = linspace(-params.spike_window_ms, params.spike_window_ms, length(wf));
        plot(t_local, wf, 'b-', 'LineWidth', 1);
        hold on;
        xline(0, 'r--', 'LineWidth', 0.5);
        yline(0, 'k:', 'LineWidth', 0.5);
        hold off;
        title(sprintf('#%d', i), 'FontSize', 7);
        set(gca, 'FontSize', 6, 'XTick', [], 'YTick', []);
        xlim([-params.spike_window_ms, params.spike_window_ms]);
    end
    
    sgtitle(sprintf('Individual CAP Waveforms (First %d of %d)', n_show, n_spikes));
    saveas(fig3, fullfile(output_dir, 'cap_individual.png'));
    saveas(fig3, fullfile(output_dir, 'cap_individual.fig'));
end

% Figure 4: Temporal Analysis
if n_spikes > 1
    fig4 = figure('Position', [200, 200, 1400, 600], 'Name', 'Temporal Analysis');
    
    subplot(2,3,1);
    plot(spike_params.time, spike_params.amplitude, 'b.', 'MarkerSize', 4);
    xlabel('Time (s)');
    ylabel('Amplitude');
    title('Amplitude Over Time');
    
    subplot(2,3,2);
    plot(spike_params.time, spike_params.half_width, 'r.', 'MarkerSize', 4);
    xlabel('Time (s)');
    ylabel('Half-Width (ms)');
    title('Half-Width Over Time');
    
    subplot(2,3,3);
    plot(spike_params.time(2:end), isi_ms, 'g.', 'MarkerSize', 4);
    xlabel('Time (s)');
    ylabel('ISI (ms)');
    title('ISI Over Time');
    
    subplot(2,3,4);
    plot(spike_params.time(2:end), inst_freq, 'm.', 'MarkerSize', 4);
    xlabel('Time (s)');
    ylabel('Frequency (Hz)');
    title('Instantaneous Frequency Over Time');
    
    subplot(2,3,5);
    valid_rt = spike_params.rise_time(~isnan(spike_params.rise_time));
    valid_dt = spike_params.decay_time(~isnan(spike_params.decay_time));
    if ~isempty(valid_rt) && ~isempty(valid_dt)
        scatter(valid_rt, valid_dt, 20, 'filled');
        hold on;
        plot([0, max([valid_rt; valid_dt])], [0, max([valid_rt; valid_dt])], 'k--');
        hold off;
        xlabel('Rise Time (ms)');
        ylabel('Decay Time (ms)');
        title('Rise vs Decay Time');
    end
    
    subplot(2,3,6);
    histogram(spike_params.duration, 30, 'FaceColor', [0.8, 0.5, 0.3], 'EdgeColor', 'none');
    hold on;
    xline(result.summary.mean_duration, 'r--', 'LineWidth', 2);
    hold off;
    xlabel('Duration (ms)');
    ylabel('Count');
    title(sprintf('Duration Distribution (Mean: %.2f ms)', result.summary.mean_duration));
    
    sgtitle('Vagus Nerve CAP - Temporal Analysis');
    saveas(fig4, fullfile(output_dir, 'cap_temporal.png'));
    saveas(fig4, fullfile(output_dir, 'cap_temporal.fig'));
end

%% ==================== EXPORT DATA ====================
fprintf('Exporting data...\n');

% Create spike table
if n_spikes > 0
    spike_table = table();
    spike_table.SpikeNumber = (1:n_spikes)';
    spike_table.Time_s = spike_params.time;
    spike_table.Amplitude = spike_params.amplitude;
    spike_table.HalfWidth_ms = spike_params.half_width;
    spike_table.Duration_ms = spike_params.duration;
    spike_table.RiseTime_ms = spike_params.rise_time;
    spike_table.DecayTime_ms = spike_params.decay_time;
    spike_table.PreNegative = spike_params.pre_negative;
    spike_table.PostNegative = spike_params.post_negative;
    spike_table.Symmetry = spike_params.symmetry;
    
    if n_spikes > 1
        spike_table.ISI_ms = [NaN; isi_ms];
        spike_table.InstFreq_Hz = [NaN; inst_freq];
    else
        spike_table.ISI_ms = NaN;
        spike_table.InstFreq_Hz = NaN;
    end
    
    writetable(spike_table, fullfile(output_dir, 'cap_parameters.csv'));
    fprintf('       Saved: cap_parameters.csv\n');
end

% Save summary
fid = fopen(fullfile(output_dir, 'analysis_summary.txt'), 'w');
fprintf(fid, 'VAGUS NERVE CAP ANALYSIS SUMMARY\n');
fprintf(fid, '=================================\n\n');
fprintf(fid, 'File: %s\n', filepath);
fprintf(fid, 'Sampling Rate: %d Hz\n', fs);
fprintf(fid, 'Recording Duration: %.2f s (%.2f min)\n\n', total_time, total_time/60);
fprintf(fid, 'Detection Parameters:\n');
fprintf(fid, '  Min amplitude: %.1f\n', params.min_amplitude);
fprintf(fid, '  Adaptive threshold: %.1f\n', adaptive_threshold);
fprintf(fid, '  Min half-width: %.1f ms\n', params.min_half_width_ms);
fprintf(fid, '  Max half-width: %.1f ms\n', params.max_half_width_ms);
fprintf(fid, '\nResults:\n');
fprintf(fid, '  Total CAPs detected: %d\n', n_spikes);
fprintf(fid, '  Mean firing rate: %.2f Hz\n', mean_firing_rate);
fprintf(fid, '  Mean amplitude: %.1f +/- %.1f\n', result.summary.mean_amplitude, result.summary.std_amplitude);
fprintf(fid, '  Mean half-width: %.2f +/- %.2f ms\n', result.summary.mean_half_width, result.summary.std_half_width);
fprintf(fid, '  Mean duration: %.2f +/- %.2f ms\n', result.summary.mean_duration, result.summary.std_duration);
fprintf(fid, '  Mean ISI: %.2f +/- %.2f ms\n', mean_isi, std_isi);
fprintf(fid, '  ISI CV: %.2f\n', cv_isi);
fclose(fid);
fprintf('       Saved: analysis_summary.txt\n');

% Save MATLAB result
save(fullfile(output_dir, 'analysis_result.mat'), 'result');
fprintf('       Saved: analysis_result.mat\n');

fprintf('\n============================================\n');
fprintf('Analysis complete! Results saved to: %s\n', output_dir);
fprintf('============================================\n');

end
