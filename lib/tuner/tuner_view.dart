// lib/tuner/tuner_view.dart
//
// Minimal, accurate and polished guitar tuner UI (English)
// - Auto / Manual string selection (chips)
// - Smooth needle with AnimatedAlign
// - Minimal text, high contrast, accessible sizes
// - Requires: TunerViewModel with `guitarStrings`, `selectedString`,
//   `selectStringByNumber(int)`, `clearSelectedString()`, `toggleListening()`, and state fields.

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:guitartuner/tuner/tuner_vm.dart';

int _alphaFromOpacity(double opacity) => (opacity * 255).round().clamp(0, 255);

class TunerView extends StatelessWidget {
  final TunerViewModel? viewModel;
  const TunerView({super.key, this.viewModel});

  TunerViewModel _vm(BuildContext context) {
    if (viewModel != null) return viewModel!;
    return Provider.of<TunerViewModel>(context, listen: true);
  }

  @override
  Widget build(BuildContext context) {
    final vm = _vm(context);
    final isPortrait = MediaQuery.of(context).size.height > MediaQuery.of(context).size.width;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        minimum: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        child: Column(
          children: [
            // Header
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Guitar Tuner',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                            color: Theme.of(context).textTheme.headlineSmall?.color,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          vm.getStatusText(),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: vm.state.statusColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                  _ConfidenceDot(vm: vm),
                ],
              ),
            ),

            // String selector - selalu di atas
            _CompactStringSelector(vm: vm),
            const SizedBox(height: 16),

            // Main content area - menggunakan sisa ruang yang tersedia
            Expanded(
              child: isPortrait 
                  ? _buildPortraitContent(vm, context)
                  : _buildLandscapeContent(vm, context),
            ),

            // Bottom controls
            Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 8),
              child: Column(
                children: [
                  _ListenButton(vm: vm),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPortraitContent(TunerViewModel vm, BuildContext context) {
    return Column(
      children: [
        // Note display
        Expanded(
          flex: 3,
          child: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _NoteDisplay(vm: vm),
                const SizedBox(height: 16),
                Column(
                  children: [
                    Text(
                      vm.state.frequencyDisplay,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: Theme.of(context).textTheme.bodyLarge?.color,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Opacity(
                      opacity: 0.85,
                      child: Text(
                        vm.state.targetFrequency == null 
                          ? '-- Hz' 
                          : '${vm.state.targetFrequency!.toStringAsFixed(1)} Hz',
                        style: const TextStyle(fontSize: 11),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),

        // Needle gauge
        Expanded(
          flex: 2,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(
                height: 100,
                child: _NeedleGauge(vm: vm),
              ),
              const SizedBox(height: 12),
              _AmplitudeIndicator(vm: vm),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildLandscapeContent(TunerViewModel vm, BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // Left side - Note display
        Expanded(
          flex: 2,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _NoteDisplay(vm: vm),
              const SizedBox(height: 16),
              Column(
                children: [
                  Text(
                    vm.state.frequencyDisplay,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: Theme.of(context).textTheme.bodyLarge?.color,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Opacity(
                    opacity: 0.85,
                    child: Text(
                      vm.state.targetFrequency == null 
                        ? '-- Hz' 
                        : '${vm.state.targetFrequency!.toStringAsFixed(1)} Hz',
                      style: const TextStyle(fontSize: 11),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        // Right side - Gauge
        Expanded(
          flex: 3,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(
                height: 120,
                child: _NeedleGauge(vm: vm),
              ),
              const SizedBox(height: 16),
              _AmplitudeIndicator(vm: vm),
            ],
          ),
        ),
      ],
    );
  }
}

// ----------------- COMPACT STRING SELECTOR -----------------

class _CompactStringSelector extends StatelessWidget {
  final TunerViewModel vm;
  const _CompactStringSelector({required this.vm});

  @override
  Widget build(BuildContext context) {
    final strings = vm.guitarStrings;
    final selected = vm.selectedString;
    final isAuto = selected == null;

    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor.withOpacity(0.9),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Auto button
          _StringButton(
            label: 'AUTO',
            isSelected: isAuto,
            color: vm.state.statusColor,
            onTap: () => vm.clearSelectedString(),
            accentColor: isAuto ? vm.state.statusColor : null,
          ),
          const SizedBox(height: 8),
          
          // Divider
          Container(
            height: 1,
            color: Theme.of(context).dividerColor.withOpacity(0.2),
          ),
          const SizedBox(height: 8),
          
          // Guitar strings in a compact grid
          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: 3,
            mainAxisSpacing: 6,
            crossAxisSpacing: 6,
            childAspectRatio: 2.2,
            children: strings.map((s) {
              final bool isSelected = selected?.stringNumber == s.stringNumber;
              return _StringButton(
                label: '${s.stringNumber} ${s.name}',
                isSelected: isSelected,
                color: vm.state.statusColor,
                onTap: () => vm.selectStringByNumber(s.stringNumber),
                accentColor: isSelected ? vm.state.statusColor : null,
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}

class _StringButton extends StatelessWidget {
  final String label;
  final bool isSelected;
  final Color color;
  final VoidCallback onTap;
  final Color? accentColor;

  const _StringButton({
    required this.label,
    required this.isSelected,
    required this.color,
    required this.onTap,
    this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected
              ? color.withOpacity(0.15)
              : Theme.of(context).hoverColor.withOpacity(0.3),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isSelected ? color.withOpacity(0.4) : Colors.transparent,
            width: 1.5,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (isSelected && accentColor != null)
              Container(
                width: 6,
                height: 6,
                margin: const EdgeInsets.only(right: 4),
                decoration: BoxDecoration(
                  color: accentColor,
                  shape: BoxShape.circle,
                ),
              ),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                color: isSelected 
                    ? Theme.of(context).colorScheme.primary
                    : Theme.of(context).textTheme.bodyMedium?.color?.withOpacity(0.8),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ----------------- SUBWIDGETS -----------------

class _NoteDisplay extends StatelessWidget {
  final TunerViewModel vm;
  const _NoteDisplay({super.key, required this.vm});

  @override
  Widget build(BuildContext context) {
    final String note = vm.state.closestNote ?? '--';
    final Color bg = vm.state.statusColor.withAlpha(_alphaFromOpacity(0.12));

    return Container(
      width: 120,
      height: 120,
      decoration: BoxDecoration(
        color: bg,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(_alphaFromOpacity(0.12)),
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
          BoxShadow(
            color: vm.state.statusColor.withAlpha(_alphaFromOpacity(0.05)),
            blurRadius: 16,
            spreadRadius: 1,
          ),
        ],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Outer ring
          Container(
            width: 120,
            height: 120,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: vm.state.statusColor.withAlpha(_alphaFromOpacity(0.2)),
                width: 2,
              ),
            ),
          ),
          
          // Main content
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                note,
                style: TextStyle(
                  fontSize: 36,
                  fontWeight: FontWeight.w800,
                  color: vm.state.statusColor,
                  shadows: [
                    Shadow(
                      color: vm.state.statusColor.withAlpha(_alphaFromOpacity(0.3)),
                      blurRadius: 8,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
                decoration: BoxDecoration(
                  color: vm.state.statusColor.withAlpha(_alphaFromOpacity(0.1)),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Text(
                  vm.state.centsDisplay,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: vm.state.statusColor,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _NeedleGauge extends StatelessWidget {
  final TunerViewModel vm;
  const _NeedleGauge({super.key, required this.vm});

  @override
  Widget build(BuildContext context) {
    final double pos = vm.getNeedlePosition().clamp(-1.0, 1.0);

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Expanded(
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Gauge background
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  gradient: LinearGradient(
                    colors: [
                      Theme.of(context).cardColor.withOpacity(0.8),
                      Theme.of(context).cardColor.withOpacity(0.95),
                    ],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.05),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: CustomPaint(
                  size: const Size(double.infinity, double.infinity),
                  painter: _GaugePainter(
                    position: pos,
                    color: vm.state.statusColor,
                  ),
                ),
              ),

              // Smooth animated needle
              Positioned.fill(
                child: AnimatedAlign(
                  alignment: Alignment(pos, 0),
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutBack,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 2.5,
                        height: 32,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              vm.state.statusColor,
                              vm.state.statusColor.withOpacity(0.7),
                            ],
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                          ),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: vm.state.statusColor,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: vm.state.statusColor.withAlpha(_alphaFromOpacity(0.4)),
                              blurRadius: 6,
                              spreadRadius: 1,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),

        // Scale labels
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20.0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('-50¢', style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: Theme.of(context).textTheme.bodySmall?.color?.withOpacity(0.7),
              )),
              Text('PERFECT', style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: vm.state.statusColor,
              )),
              Text('+50¢', style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: Theme.of(context).textTheme.bodySmall?.color?.withOpacity(0.7),
              )),
            ],
          ),
        ),
      ],
    );
  }
}

class _GaugePainter extends CustomPainter {
  final double position;
  final Color color;
  const _GaugePainter({required this.position, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final Paint base = Paint()
      ..color = Colors.grey.shade300.withAlpha(_alphaFromOpacity(0.15))
      ..strokeWidth = 8
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final Paint perfectZone = Paint()
      ..color = color.withAlpha(_alphaFromOpacity(0.08))
      ..style = PaintingStyle.fill;

    final double gaugeHeight = size.height * 0.6;
    final Rect rect = Offset(0, (size.height - gaugeHeight) / 2) & Size(size.width, gaugeHeight);
    final double radius = rect.height / 2;

    // Draw main gauge
    final Path path = Path()..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(radius)));
    canvas.drawPath(path, base);

    // Draw perfect zone (center)
    final double centerWidth = size.width * 0.14;
    final Rect centerRect = Rect.fromCenter(
      center: Offset(size.width / 2, size.height / 2),
      width: centerWidth,
      height: gaugeHeight,
    );
    canvas.drawRRect(RRect.fromRectAndRadius(centerRect, Radius.circular(radius)), perfectZone);

    // Draw center line
    final Paint centerLine = Paint()
      ..color = color.withAlpha(_alphaFromOpacity(0.3))
      ..strokeWidth = 1.5;
    canvas.drawLine(
      Offset(size.width / 2, rect.top),
      Offset(size.width / 2, rect.bottom),
      centerLine,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

class _AmplitudeIndicator extends StatelessWidget {
  final TunerViewModel vm;
  const _AmplitudeIndicator({super.key, required this.vm});

  @override
  Widget build(BuildContext context) {
    final double norm = vm.state.normalizedAmplitude;
    final bool hasValidData = vm.state.hasValidData;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor.withOpacity(0.8),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'SIGNAL',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: Theme.of(context).textTheme.bodySmall?.color?.withOpacity(0.6),
                  letterSpacing: 0.5,
                ),
              ),
              if (!hasValidData)
                Text(
                  vm.getErrorText(),
                  style: TextStyle(
                    fontSize: 10,
                    color: Colors.orange.shade700,
                    fontWeight: FontWeight.w500,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          
          // Amplitude bar
          Container(
            height: 5,
            decoration: BoxDecoration(
              color: Colors.grey.shade300.withAlpha(_alphaFromOpacity(0.08)),
              borderRadius: BorderRadius.circular(2.5),
            ),
            child: FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: norm.clamp(0.02, 1.0),
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      hasValidData ? vm.state.statusColor : Colors.grey.shade500,
                      hasValidData ? vm.state.statusColor.withOpacity(0.7) : Colors.grey.shade400,
                    ],
                  ),
                  borderRadius: BorderRadius.circular(2.5),
                  boxShadow: [
                    BoxShadow(
                      color: (hasValidData ? vm.state.statusColor : Colors.grey.shade500)
                          .withAlpha(_alphaFromOpacity(0.3)),
                      blurRadius: 3,
                      offset: const Offset(0, 1),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ConfidenceDot extends StatelessWidget {
  final TunerViewModel vm;
  const _ConfidenceDot({super.key, required this.vm});

  @override
  Widget build(BuildContext context) {
    final double conf = vm.state.confidence.clamp(0.0, 1.0);
    final double size = 8 + conf * 4;
    final bool hasValidData = vm.state.hasValidData;
    final Color color = hasValidData ? vm.state.statusColor : Colors.grey.shade500;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: color.withAlpha(_alphaFromOpacity(0.4)),
            blurRadius: 6,
            spreadRadius: 0.5,
          ),
        ],
      ),
      child: Center(
        child: Icon(
          hasValidData ? Icons.circle : Icons.circle_outlined,
          size: 4,
          color: Colors.white,
        ),
      ),
    );
  }
}

class _ListenButton extends StatelessWidget {
  final TunerViewModel vm;
  const _ListenButton({super.key, required this.vm});

  @override
  Widget build(BuildContext context) {
    final bool listening = vm.state.isListening;
    
    return GestureDetector(
      onTap: vm.toggleListening,
      onLongPress: vm.clearSelectedString,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        width: 60,
        height: 60,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: listening
                ? [
                    vm.state.statusColor,
                    vm.state.statusColor.withOpacity(0.9),
                  ]
                : [
                    Theme.of(context).primaryColor,
                    Theme.of(context).primaryColor.withOpacity(0.9),
                  ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withAlpha(_alphaFromOpacity(0.2)),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
            if (listening)
              BoxShadow(
                color: vm.state.statusColor.withAlpha(_alphaFromOpacity(0.3)),
                blurRadius: 16,
                spreadRadius: 1,
              ),
          ],
        ),
        child: Icon(
          listening ? Icons.mic : Icons.mic_none,
          size: 28,
          color: Colors.white,
        ),
      ),
    );
  }
}