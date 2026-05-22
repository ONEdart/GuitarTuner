// lib/tuner/tuner_vm.dart
import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:sound_stream/sound_stream.dart';

/// TunerViewModel
/// - Auto (default): tries to detect which string is sounding.
/// - Manual: when user chooses a string, VM will use that string as the target and apply stricter validation.
/// - Public API: startListening(), stopListening(), toggleListening(),
///               selectStringByNumber(int), clearSelectedString(),
///               setA4(double), get guitarStrings, get selectedString.
enum TuningStatus { flat, inTune, sharp }
enum TunerError { noPermission, noInput, tooNoisy, outOfRange, analyzing }

class GuitarString {
  final String name;
  final double frequency;
  final int octave;
  final int stringNumber;

  const GuitarString({
    required this.name,
    required this.frequency,
    required this.octave,
    required this.stringNumber,
  });
}

/// Simple range container to avoid record/tuple getter issues.
class FrequencyRange {
  final double min;
  final double max;
  const FrequencyRange(this.min, this.max);
}

class TunerState {
  final double? currentFrequency;
  final String? closestNote;
  final double? targetFrequency;
  final double centsDifference;
  final TuningStatus status;
  final bool isListening;
  final double confidence;
  final TunerError? error;
  final double amplitude;
  final bool isProcessing;

  const TunerState({
    this.currentFrequency,
    this.closestNote,
    this.targetFrequency,
    this.centsDifference = 0.0,
    this.status = TuningStatus.flat,
    this.isListening = false,
    this.confidence = 0.0,
    this.error,
    this.amplitude = 0.0,
    this.isProcessing = false,
  });

  TunerState copyWith({
    double? currentFrequency,
    String? closestNote,
    double? targetFrequency,
    double? centsDifference,
    TuningStatus? status,
    bool? isListening,
    double? confidence,
    TunerError? error,
    double? amplitude,
    bool? isProcessing,
  }) {
    return TunerState(
      currentFrequency: currentFrequency ?? this.currentFrequency,
      closestNote: closestNote ?? this.closestNote,
      targetFrequency: targetFrequency ?? this.targetFrequency,
      centsDifference: centsDifference ?? this.centsDifference,
      status: status ?? this.status,
      isListening: isListening ?? this.isListening,
      confidence: confidence ?? this.confidence,
      error: error ?? this.error,
      amplitude: amplitude ?? this.amplitude,
      isProcessing: isProcessing ?? this.isProcessing,
    );
  }
}

class TunerViewModel extends ChangeNotifier {
  // ============ STATE ============
  TunerState _state = TunerState();
  TunerState get state => _state;

  // Manual selection:
  GuitarString? _selectedString;
  GuitarString? get selectedString => _selectedString;
  bool get isManual => _selectedString != null;

  // ============ GUITAR STRINGS DATA ============
  static const List<GuitarString> _guitarStrings = [
    GuitarString(name: 'E', frequency: 82.41, octave: 2, stringNumber: 6), // 6
    GuitarString(name: 'A', frequency: 110.00, octave: 2, stringNumber: 5), // 5
    GuitarString(name: 'D', frequency: 146.83, octave: 3, stringNumber: 4), // 4
    GuitarString(name: 'G', frequency: 196.00, octave: 3, stringNumber: 3), // 3
    GuitarString(name: 'B', frequency: 246.94, octave: 3, stringNumber: 2), // 2
    GuitarString(name: 'E', frequency: 329.63, octave: 4, stringNumber: 1), // 1
  ];

  /// Public getter for UI
  List<GuitarString> get guitarStrings => _guitarStrings;

  // Map from stringNumber -> FrequencyRange for validation (manual mode uses this)
  static final Map<int, FrequencyRange> _stringRangesByNumber = {
    6: FrequencyRange(75.0, 90.0), // low E (6)
    5: FrequencyRange(105.0, 115.0), // A (5)
    4: FrequencyRange(140.0, 155.0), // D (4)
    3: FrequencyRange(190.0, 205.0), // G (3)
    2: FrequencyRange(240.0, 255.0), // B (2)
    1: FrequencyRange(320.0, 340.0), // high E (1)
  };

  // ============ AUDIO PROCESSING ============
  final RecorderStream _recorder = RecorderStream();
  StreamSubscription<Uint8List>? _audioSubscription;

  // Parameters
  static const int _sampleRate = 44100;
  static const int _bufferSize = 8192;
  static const double _noiseGateThreshold = 0.001;
  static const double _minConfidence = 0.15;

  List<double> _audioBuffer = [];
  final List<double> _frequencyHistory = [];
  static const int _historySize = 7;
  int _errorCounter = 0;
  static const int _maxErrorCount = 5;

  // Tuning parameters
  static const double _tuningTolerance = 5.0; // cents
  static const double _a4Reference = 440.0;
  double _calibrationOffset = 0.0; // (A4 - 440) in Hz

  static const double _minGuitarFrequency = 70.0;
  static const double _maxGuitarFrequency = 400.0;

  // ============ PUBLIC API for manual control ============

  /// Select a string to tune manually by its string number (1..6).
  /// Passing an invalid number clears selection.
  void selectStringByNumber(int stringNumber) {
    try {
      final s = _guitarStrings.firstWhere((g) => g.stringNumber == stringNumber);
      _selectedString = s;
      // When user selects manually, set targetFrequency immediately so UI updates instantly.
      final target = s.frequency * (1 + _calibrationOffset / _a4Reference);
      _updateState(_state.copyWith(closestNote: s.name, targetFrequency: target));
    } catch (e) {
      clearSelectedString();
    }
  }

  /// Clear manual selection and return to auto mode.
  void clearSelectedString() {
    _selectedString = null;
    _updateState(_state.copyWith(closestNote: null, targetFrequency: null));
  }

  /// Set A4 calibration in Hz (e.g. 441.0). VM stores offset relative to 440.
  void setA4(double hz) {
    _calibrationOffset = hz - _a4Reference;
    // If a string is selected, update its target frequency presentation.
    if (_selectedString != null) {
      final target = _selectedString!.frequency * (1 + _calibrationOffset / _a4Reference);
      _updateState(_state.copyWith(targetFrequency: target));
    }
  }

  // ============ LIFECYCLE ============

  Future<void> initialize() async {
    try {
      await _recorder.initialize(sampleRate: _sampleRate);
      _updateState(_state.copyWith(error: null));
    } catch (e) {
      _updateState(_state.copyWith(error: TunerError.noPermission));
    }
  }

  Future<void> startListening() async {
    if (_state.isListening) return;
    try {
      await _recorder.start();
      _audioSubscription = _recorder.audioStream.listen(_processAudioChunk);
      _updateState(_state.copyWith(isListening: true, error: null, isProcessing: false));
      _errorCounter = 0;
      _frequencyHistory.clear();
    } catch (e) {
      _updateState(_state.copyWith(error: TunerError.noInput));
    }
  }

  Future<void> stopListening() async {
    if (!_state.isListening) return;
    await _audioSubscription?.cancel();
    await _recorder.stop();
    _audioBuffer.clear();
    _frequencyHistory.clear();
    _updateState(_state.copyWith(
      isListening: false,
      currentFrequency: null,
      closestNote: null,
      targetFrequency: null,
      centsDifference: 0.0,
      status: TuningStatus.flat,
      confidence: 0.0,
      amplitude: 0.0,
      isProcessing: false,
    ));
  }

  void toggleListening() => _state.isListening ? stopListening() : startListening();

  // ============ AUDIO PROCESSING PIPELINE ============
  void _processAudioChunk(Uint8List chunk) {
    if (!_state.isProcessing) _updateState(_state.copyWith(isProcessing: true));
    try {
      if (chunk.length < 4) return;
      final Int16List samples = Int16List.view(chunk.buffer, 0, chunk.length ~/ 2);
      final List<double> floatSamples = List<double>.filled(samples.length, 0.0);
      double sum = 0.0;
      for (int i = 0; i < samples.length; i++) {
        floatSamples[i] = samples[i] / 32768.0;
        sum += floatSamples[i];
      }
      final double dcOffset = sum / samples.length;
      for (int i = 0; i < floatSamples.length; i++) floatSamples[i] -= dcOffset;
      _audioBuffer.addAll(floatSamples);
      if (_audioBuffer.length >= _bufferSize) {
        final bufferToProcess = _audioBuffer.sublist(0, _bufferSize);
        _audioBuffer = _audioBuffer.sublist(_bufferSize);
        _analyzeAudio(bufferToProcess);
      }
    } catch (e) {
      _updateState(_state.copyWith(isProcessing: false));
    }
  }

  void _analyzeAudio(List<double> samples) {
    final windowed = _applyBlackmanWindow(samples);
    final amplitude = _calculateRMS(windowed);
    final double adaptiveThreshold = _calculateAdaptiveNoiseThreshold(amplitude);

    if (amplitude < adaptiveThreshold) {
      if (_errorCounter < _maxErrorCount) _errorCounter++;
      if (_errorCounter >= _maxErrorCount && !_state.hasValidData) {
        _updateState(_state.copyWith(amplitude: amplitude, error: TunerError.tooNoisy, isProcessing: false));
      } else {
        _updateState(_state.copyWith(amplitude: amplitude, isProcessing: false));
      }
      return;
    } else {
      _errorCounter = max(0, _errorCounter - 2);
    }

    final filtered = _gentlePreEmphasisFilter(windowed);
    final double yinFreq = _detectPitchYIN(filtered);
    final double autocorrFreq = _detectPitchAutocorrelation(filtered);
    double frequency = _selectBestFrequency(yinFreq, autocorrFreq, filtered);

    // If manual mode, run stricter validation against the chosen string range
    if (!_validateFrequency(frequency, amplitude)) {
      if (_state.hasValidData) {
        _updateState(_state.copyWith(isProcessing: false));
        return;
      }
      if (_errorCounter < _maxErrorCount) {
        _errorCounter++;
        _updateState(_state.copyWith(isProcessing: false));
        return;
      }
      _updateState(_state.copyWith(error: TunerError.outOfRange, isProcessing: false));
      return;
    }

    _errorCounter = 0;

    _frequencyHistory.add(frequency);
    if (_frequencyHistory.length > _historySize) _frequencyHistory.removeAt(0);

    if (_frequencyHistory.length < 3) {
      _updateState(_state.copyWith(amplitude: amplitude, isProcessing: false));
      return;
    }

    final smoothedFrequency = _enhancedMedianFilter(_frequencyHistory);
    final confidence = _calculateGuitarSpecificConfidence(filtered, smoothedFrequency);
    final double adaptiveMinConfidence = _calculateAdaptiveConfidenceThreshold();

    if (confidence < adaptiveMinConfidence && _frequencyHistory.length < 5) {
      _updateState(_state.copyWith(amplitude: amplitude, isProcessing: false));
      return;
    }

    // Determine string: if manual, use it; otherwise auto-detect
    final GuitarString closestString = _selectedString ?? _findPreciseStringMatch(smoothedFrequency);
    final targetFreq = closestString.frequency * (1 + _calibrationOffset / _a4Reference);
    final cents = _calculateCents(smoothedFrequency, targetFreq);
    final status = _determineStatus(cents);

    _updateState(_state.copyWith(
      currentFrequency: smoothedFrequency,
      closestNote: closestString.name,
      targetFrequency: targetFreq,
      centsDifference: cents,
      status: status,
      confidence: confidence,
      amplitude: amplitude,
      error: null,
      isProcessing: false,
    ));
  }

  // ============ ALGORITHMS (kept from original, unchanged in spirit) ============
  List<double> _applyBlackmanWindow(List<double> samples) {
    final windowed = List<double>.filled(samples.length, 0.0);
    final int n = samples.length;
    const double alpha = 0.16;
    const double a0 = (1 - alpha) / 2;
    const double a1 = 0.5;
    const double a2 = alpha / 2;
    for (int i = 0; i < n; i++) {
      final double window = a0 - a1 * cos(2 * pi * i / (n - 1)) + a2 * cos(4 * pi * i / (n - 1));
      windowed[i] = samples[i] * window;
    }
    return windowed;
  }

  double _calculateRMS(List<double> samples) {
    double sum = 0.0;
    for (final sample in samples) sum += sample * sample;
    return sqrt(sum / samples.length);
  }

  double _calculateAdaptiveNoiseThreshold(double currentAmplitude) {
    if (_frequencyHistory.isNotEmpty) {
      final double lastFreq = _frequencyHistory.last;
      if (lastFreq > 200) return _noiseGateThreshold * 0.7;
      if (lastFreq < 90) return _noiseGateThreshold * 1.3;
    }
    // If manual, slightly lower threshold for the selected string (helps quiet strings)
    if (isManual) return _noiseGateThreshold * 0.85;
    return _noiseGateThreshold;
  }

  List<double> _gentlePreEmphasisFilter(List<double> samples) {
    final filtered = List<double>.filled(samples.length, 0.0);
    const double alpha = 0.5;
    filtered[0] = samples[0];
    for (int i = 1; i < samples.length; i++) filtered[i] = samples[i] - alpha * samples[i - 1];
    return filtered;
  }

  double _detectPitchYIN(List<double> samples) {
    final int n = samples.length;
    final int tauMax = min(n ~/ 2, (_sampleRate / 40).round());
    final List<double> diff = List<double>.filled(tauMax, 0.0);
    for (int tau = 0; tau < tauMax; tau++) {
      double sum = 0.0;
      for (int j = 0; j < n - tau; j++) {
        final double delta = samples[j] - samples[j + tau];
        sum += delta * delta;
      }
      diff[tau] = sum;
    }
    final List<double> cmndf = List<double>.filled(tauMax, 0.0);
    cmndf[0] = 1.0;
    double runningSum = 0.0;
    for (int tau = 1; tau < tauMax; tau++) {
      runningSum += diff[tau];
      cmndf[tau] = diff[tau] * tau / max(runningSum, 1e-10);
    }
    const double lowFreqThreshold = 0.2;
    const double highFreqThreshold = 0.1;
    int tau = 2;
    while (tau < tauMax - 1) {
      final double threshold = tau > (_sampleRate / 150).round() ? lowFreqThreshold : highFreqThreshold;
      if (cmndf[tau] < threshold) {
        if (cmndf[tau] < cmndf[tau - 1] && cmndf[tau] < cmndf[tau + 1]) {
          final double alpha = cmndf[tau - 1];
          final double beta = cmndf[tau];
          final double gamma = cmndf[tau + 1];
          final double denom = 2 * (alpha - 2 * beta + gamma);
          if (denom.abs() > 1e-10) {
            final double offset = (alpha - gamma) / denom;
            final double bestTau = tau + offset;
            return _sampleRate / bestTau;
          }
          return _sampleRate / tau;
        }
      }
      tau++;
    }
    return 0.0;
  }

  double _detectPitchAutocorrelation(List<double> samples) {
    final int n = samples.length;
    final int halfN = n ~/ 2;
    final List<double> autocorr = List<double>.filled(halfN, 0.0);
    for (int lag = 0; lag < halfN; lag++) {
      double sum = 0.0;
      for (int i = 0; i < n - lag; i++) sum += samples[i] * samples[i + lag];
      autocorr[lag] = sum;
    }
    int bestLag = 0;
    double bestValue = 0.0;
    for (int lag = 10; lag < halfN - 1; lag++) {
      if (autocorr[lag] > autocorr[lag - 1] && autocorr[lag] > autocorr[lag + 1]) {
        if (autocorr[lag] > bestValue) {
          bestValue = autocorr[lag];
          bestLag = lag;
        }
      }
    }
    if (bestValue > 0.05 * autocorr[0] && bestLag > 0) {
      final double alpha = autocorr[bestLag - 1];
      final double beta = autocorr[bestLag];
      final double gamma = autocorr[bestLag + 1];
      final double denom = 2 * (alpha - 2 * beta + gamma);
      if (denom.abs() > 1e-10) {
        final double offset = (alpha - gamma) / denom;
        final double preciseLag = bestLag + offset;
        return _sampleRate / preciseLag;
      }
      return _sampleRate / bestLag;
    }
    return 0.0;
  }

  double _selectBestFrequency(double yinFreq, double autocorrFreq, List<double> samples) {
    if (yinFreq > 0 && autocorrFreq > 0) {
      if ((yinFreq - autocorrFreq).abs() / yinFreq < 0.02) return (yinFreq + autocorrFreq) / 2;
      if (yinFreq > 100 && yinFreq < 120) {
        final double yinPeriodicity = _calculatePeriodicity(samples, yinFreq);
        final double autocorrPeriodicity = _calculatePeriodicity(samples, autocorrFreq);
        return yinPeriodicity > autocorrPeriodicity ? yinFreq : autocorrFreq;
      }
      return yinFreq;
    }
    return yinFreq > 0 ? yinFreq : autocorrFreq;
  }

  bool _validateFrequency(double frequency, double amplitude) {
    if (frequency < _minGuitarFrequency || frequency > _maxGuitarFrequency) return false;

    // If manual: stricter check against the selected string's defined range
    if (_selectedString != null) {
      final range = _stringRangesByNumber[_selectedString!.stringNumber];
      if (range != null) {
        final double minR = range.min;
        final double maxR = range.max;
        // Use a slightly expanded window (±8%) to allow vibrato and playing inaccuracies
        final double lower = minR * 0.92;
        final double upper = maxR * 1.08;
        return frequency >= lower && frequency <= upper;
      }
    }

    // Auto heuristics: A-string needs stronger amplitude
    if (frequency > 105 && frequency < 115) return amplitude > _noiseGateThreshold * 2;

    return true;
  }

  double _enhancedMedianFilter(List<double> values) {
    if (values.isEmpty) return 0.0;
    final cleanedValues = _removeOutliers(values);
    final weightedValues = <double>[];
    for (int i = 0; i < cleanedValues.length; i++) {
      final double weight = (i + 1) / cleanedValues.length;
      for (int j = 0; j < (weight * 3).round(); j++) weightedValues.add(cleanedValues[i]);
    }
    weightedValues.sort();
    return weightedValues[weightedValues.length ~/ 2];
  }

  List<double> _removeOutliers(List<double> values) {
    if (values.length < 3) return values;
    values.sort();
    final double q1 = values[values.length ~/ 4];
    final double q3 = values[3 * values.length ~/ 4];
    final double iqr = q3 - q1;
    final double lowerBound = q1 - 1.5 * iqr;
    final double upperBound = q3 + 1.5 * iqr;
    return values.where((v) => v >= lowerBound && v <= upperBound).toList();
  }

  double _calculateGuitarSpecificConfidence(List<double> samples, double frequency) {
    if (frequency < 1.0) return 0.0;
    final double periodicity = _calculatePeriodicity(samples, frequency);
    final double harmonicity = _calculateHarmonicity(samples, frequency);
    final double stabilityBonus = _calculateStabilityBonus();
    double stringSpecificBonus = 1.0;
    if (frequency > 105 && frequency < 115) {
      final double secondHarmonicStrength = _checkHarmonic(samples, frequency, 2);
      stringSpecificBonus = 1.0 + secondHarmonicStrength;
    }
    final double rawConfidence = (0.5 * periodicity + 0.3 * harmonicity + 0.2 * stabilityBonus) * stringSpecificBonus;
    return rawConfidence.clamp(0.0, 1.0);
  }

  double _calculatePeriodicity(List<double> samples, double frequency) {
    final double period = _sampleRate / frequency;
    if (period < 2 || period > samples.length / 2) return 0.0;
    int periodInt = period.round();
    double correlationSum = 0.0;
    const int numPeriods = 4;
    for (int p = 1; p <= numPeriods; p++) {
      final int currentPeriod = periodInt * p;
      if (currentPeriod >= samples.length) break;
      double correlation = 0.0;
      for (int i = 0; i < samples.length - currentPeriod; i++) correlation += samples[i] * samples[i + currentPeriod];
      correlation /= (samples.length - currentPeriod);
      correlationSum += correlation.abs();
    }
    return (correlationSum / numPeriods).clamp(0.0, 1.0);
  }

  double _calculateHarmonicity(List<double> samples, double frequency) {
    double harmonicSum = 0.0;
    int harmonicCount = 0;
    for (int h = 2; h <= 4; h++) {
      final double harmonicFreq = frequency * h;
      if (harmonicFreq < _sampleRate / 2) {
        final double harmonicStrength = _checkHarmonic(samples, frequency, h);
        harmonicSum += harmonicStrength;
        harmonicCount++;
      }
    }
    return harmonicCount > 0 ? harmonicSum / harmonicCount : 0.0;
  }

  double _checkHarmonic(List<double> samples, double frequency, int harmonic) {
    final double harmonicFreq = frequency * harmonic;
    final double harmonicPeriod = _sampleRate / harmonicFreq;
    final int harmonicPeriodInt = harmonicPeriod.round();
    if (harmonicPeriodInt >= samples.length || harmonicPeriodInt < 2) return 0.0;
    double correlation = 0.0;
    for (int i = 0; i < samples.length - harmonicPeriodInt; i++) correlation += samples[i] * samples[i + harmonicPeriodInt];
    correlation /= (samples.length - harmonicPeriodInt);
    return correlation.abs().clamp(0.0, 1.0);
  }

  double _calculateStabilityBonus() {
    if (_frequencyHistory.length < 2) return 0.0;
    double variance = 0.0;
    final double mean = _frequencyHistory.reduce((a, b) => a + b) / _frequencyHistory.length;
    for (final freq in _frequencyHistory) variance += pow(freq - mean, 2);
    variance /= _frequencyHistory.length;
    final double stdDev = sqrt(variance);
    final double stability = exp(-stdDev / 10.0);
    return stability.clamp(0.0, 1.0);
  }

  double _calculateAdaptiveConfidenceThreshold() {
    if (_frequencyHistory.isEmpty) return _minConfidence;
    final double lastFreq = _frequencyHistory.last;
    if (lastFreq > 105 && lastFreq < 115) return _minConfidence * 0.7;
    if (lastFreq < 85 || lastFreq > 300) return _minConfidence * 1.5;
    // Manual mode can accept lower confidence
    if (isManual) return _minConfidence * 0.8;
    return _minConfidence;
  }

  // ============ STRING MATCHING ============
  GuitarString _findPreciseStringMatch(double frequency) {
    GuitarString closest = _guitarStrings[0];
    double minDifference = double.infinity;
    for (final string in _guitarStrings) {
      final adjustedFreq = string.frequency * (1 + _calibrationOffset / _a4Reference);
      final double difference = (frequency - adjustedFreq).abs();
      if (difference < minDifference) {
        minDifference = difference;
        closest = string;
      }
    }

    // special-case: prefer A when frequency near 110 unless other string is significantly closer
    if (frequency > 105 && frequency < 115) {
      final double aDiff = (frequency - 110.0).abs();
      final double dDiff = (frequency - 146.83).abs();
      final double eHighDiff = (frequency - 329.63).abs();
      if (dDiff < aDiff * 0.7) {
        return _guitarStrings[2];
      } else if (eHighDiff < aDiff * 0.7) {
        return _guitarStrings[5];
      } else {
        return _guitarStrings[1];
      }
    }
    return closest;
  }

  double _calculateCents(double detectedHz, double targetHz) {
    if (detectedHz <= 0 || targetHz <= 0) return 0.0;
    return 1200 * log(detectedHz / targetHz) / ln2;
  }

  TuningStatus _determineStatus(double cents) {
    if (cents.abs() <= _tuningTolerance) return TuningStatus.inTune;
    return cents < 0 ? TuningStatus.flat : TuningStatus.sharp;
  }

  // ============ HELPERS (English UI strings) ============
  String getStatusText() {
    switch (_state.status) {
      case TuningStatus.flat:
        return 'Too low';
      case TuningStatus.inTune:
        return 'In tune';
      case TuningStatus.sharp:
        return 'Too high';
    }
  }

  String getErrorText() {
    switch (_state.error) {
      case TunerError.noPermission:
        return 'Microphone permission required';
      case TunerError.noInput:
        return 'No audio input';
      case TunerError.tooNoisy:
        return 'Too quiet or too noisy';
      case TunerError.outOfRange:
        return 'Sound out of guitar range';
      case TunerError.analyzing:
        return 'Analyzing...';
      case null:
        return '';
    }
  }

  double getNeedlePosition() {
    final clampedCents = _state.centsDifference.clamp(-50.0, 50.0);
    return clampedCents / 50.0;
  }

  void _updateState(TunerState newState) {
    _state = newState;
    notifyListeners();
  }

  @override
  void dispose() {
    _audioSubscription?.cancel();
    _recorder.stop();
    super.dispose();
  }
}

extension TunerStateExtensions on TunerState {
  Color get statusColor {
    switch (status) {
      case TuningStatus.flat:
        return const Color(0xFF4A90E2);
      case TuningStatus.inTune:
        return const Color(0xFF27AE60);
      case TuningStatus.sharp:
        return const Color(0xFFE74C3C);
    }
  }

  double get normalizedAmplitude {
    return amplitude.clamp(0.0, 0.3) / 0.3;
  }

  bool get hasValidData {
    return currentFrequency != null && confidence > 0.12 && error == null;
  }

  String get frequencyDisplay {
    if (currentFrequency == null) return '--.- Hz';
    return '${currentFrequency!.toStringAsFixed(1)} Hz';
  }

  String get centsDisplay {
    if (centsDifference.abs() < 0.1) return '0.0 cents';
    return '${centsDifference.toStringAsFixed(1)} cents';
  }
}
