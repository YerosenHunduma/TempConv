import 'package:flutter/material.dart';
import 'package:grpc/grpc_web.dart';

import 'proto/tempconv.pbgrpc.dart';

// ─── gRPC channel configuration ──────────────────────────────────────────────
// In production this URL points to the Envoy LoadBalancer external IP.
// For local development with docker-compose, use http://localhost:8080.
// The ENVOY_HOST value is injected at build time via --dart-define.
const String _envoyHost =
    String.fromEnvironment('ENVOY_HOST', defaultValue: 'http://localhost:8080');

// ─── App entry point ─────────────────────────────────────────────────────────
void main() {
  runApp(const TempConvApp());
}

class TempConvApp extends StatelessWidget {
  const TempConvApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'TempConv',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF5C6BC0),
          secondary: Color(0xFFFF7043),
          surface: Color(0xFF1A1A2E),
        ),
        scaffoldBackgroundColor: const Color(0xFF0F0F1A),
        textTheme: ThemeData.dark().textTheme.apply(fontFamily: 'Roboto'),
      ),
      home: const ConverterPage(),
    );
  }
}

// ─── Main conversion page ─────────────────────────────────────────────────────
class ConverterPage extends StatefulWidget {
  const ConverterPage({super.key});

  @override
  State<ConverterPage> createState() => _ConverterPageState();
}

class _ConverterPageState extends State<ConverterPage>
    with SingleTickerProviderStateMixin {
  // Direction toggle: true = C→F, false = F→C
  bool _celsiusToFahrenheit = true;

  final _inputController = TextEditingController();
  String _result = '';
  String _errorMessage = '';
  bool _loading = false;

  late final TempConverterClient _client;
  late final AnimationController _spinController;
  late final Animation<double> _spinAnimation;

  @override
  void initState() {
    super.initState();
    // Build gRPC-web channel pointing to the Envoy proxy.
    final uri = Uri.parse(_envoyHost);
    final channel = GrpcWebClientChannel.xhr(uri);
    _client = TempConverterClient(channel);

    _spinController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _spinAnimation = CurvedAnimation(
      parent: _spinController,
      curve: Curves.easeInOut,
    );
  }

  @override
  void dispose() {
    _inputController.dispose();
    _spinController.dispose();
    super.dispose();
  }

  // ── gRPC call ──────────────────────────────────────────────────────────────
  Future<void> _convert() async {
    final raw = _inputController.text.trim();
    final value = double.tryParse(raw);

    if (value == null) {
      setState(() {
        _errorMessage = 'Please enter a valid number.';
        _result = '';
      });
      return;
    }

    setState(() {
      _loading = true;
      _errorMessage = '';
      _result = '';
    });
    _spinController.repeat();

    try {
      if (_celsiusToFahrenheit) {
        final resp = await _client.celsiusToFahrenheit(
          CelsiusRequest()..celsius = value,
        );
        setState(() => _result =
            '${value.toStringAsFixed(2)} °C = ${resp.fahrenheit.toStringAsFixed(2)} °F');
      } else {
        final resp = await _client.fahrenheitToCelsius(
          FahrenheitRequest()..fahrenheit = value,
        );
        setState(() => _result =
            '${value.toStringAsFixed(2)} °F = ${resp.celsius.toStringAsFixed(2)} °C');
      }
    } catch (e) {
      setState(() => _errorMessage = 'Error: ${e.toString()}');
    } finally {
      setState(() => _loading = false);
      _spinController.stop();
      _spinController.reset();
    }
  }

  // ── Toggle direction ───────────────────────────────────────────────────────
  void _toggleDirection() {
    setState(() {
      _celsiusToFahrenheit = !_celsiusToFahrenheit;
      _result = '';
      _errorMessage = '';
      _inputController.clear();
    });
  }

  // ── UI ─────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final fromUnit = _celsiusToFahrenheit ? '°C' : '°F';
    final fromLabel = _celsiusToFahrenheit ? 'Celsius' : 'Fahrenheit';
    final toUnit = _celsiusToFahrenheit ? '°F' : '°C';
    final toLabel = _celsiusToFahrenheit ? 'Fahrenheit' : 'Celsius';

    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 48),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // ── Header ──────────────────────────────────────────────────
                const _GradientTitle(),
                const SizedBox(height: 40),

                // ── Card ─────────────────────────────────────────────────────
                _GlassCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Direction indicator
                      Row(
                        children: [
                          _PillLabel(fromLabel, fromUnit, primary: true),
                          const Spacer(),
                          _SwapButton(onTap: _toggleDirection),
                          const Spacer(),
                          _PillLabel(toLabel, toUnit, primary: false),
                        ],
                      ),
                      const SizedBox(height: 24),

                      // Input field
                      TextField(
                        controller: _inputController,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true, signed: true),
                        style: const TextStyle(
                            color: Colors.white, fontSize: 22),
                        decoration: InputDecoration(
                          labelText: 'Enter temperature in $fromUnit',
                          labelStyle: TextStyle(
                              color: Colors.white.withOpacity(0.55)),
                          suffixText: fromUnit,
                          suffixStyle: const TextStyle(
                              color: Color(0xFF5C6BC0),
                              fontSize: 20,
                              fontWeight: FontWeight.bold),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(
                                color: Colors.white.withOpacity(0.15)),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(
                                color: Color(0xFF5C6BC0), width: 2),
                          ),
                          filled: true,
                          fillColor: Colors.white.withOpacity(0.05),
                        ),
                        onSubmitted: (_) => _convert(),
                      ),
                      const SizedBox(height: 20),

                      // Convert button
                      SizedBox(
                        width: double.infinity,
                        height: 52,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFF5C6BC0), Color(0xFF7E57C2)],
                            ),
                            borderRadius: BorderRadius.circular(12),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF5C6BC0).withOpacity(0.4),
                                blurRadius: 16,
                                offset: const Offset(0, 6),
                              ),
                            ],
                          ),
                          child: ElevatedButton(
                            onPressed: _loading ? null : _convert,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.transparent,
                              shadowColor: Colors.transparent,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: _loading
                                ? RotationTransition(
                                    turns: _spinAnimation,
                                    child: const Icon(Icons.autorenew,
                                        color: Colors.white),
                                  )
                                : Text(
                                    'Convert  $fromUnit → $toUnit',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                      letterSpacing: 0.8,
                                    ),
                                  ),
                          ),
                        ),
                      ),

                      // Result / Error
                      if (_result.isNotEmpty) ...[
                        const SizedBox(height: 24),
                        _ResultBanner(text: _result),
                      ],
                      if (_errorMessage.isNotEmpty) ...[
                        const SizedBox(height: 24),
                        _ErrorBanner(text: _errorMessage),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Reusable widgets ─────────────────────────────────────────────────────────

class _GradientTitle extends StatelessWidget {
  const _GradientTitle();

  @override
  Widget build(BuildContext context) {
    return ShaderMask(
      shaderCallback: (bounds) => const LinearGradient(
        colors: [Color(0xFF5C6BC0), Color(0xFFFF7043)],
      ).createShader(bounds),
      child: const Text(
        'TempConv',
        style: TextStyle(
          fontSize: 48,
          fontWeight: FontWeight.w900,
          color: Colors.white,
          letterSpacing: -1.5,
        ),
      ),
    );
  }
}

class _GlassCard extends StatelessWidget {
  final Widget child;
  const _GlassCard({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.055),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withOpacity(0.1)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.3),
            blurRadius: 40,
            offset: const Offset(0, 16),
          ),
        ],
      ),
      child: child,
    );
  }
}

class _PillLabel extends StatelessWidget {
  final String label;
  final String unit;
  final bool primary;
  const _PillLabel(this.label, this.unit, {required this.primary});

  @override
  Widget build(BuildContext context) {
    final color =
        primary ? const Color(0xFF5C6BC0) : const Color(0xFFFF7043);
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: color.withOpacity(0.15),
            borderRadius: BorderRadius.circular(30),
            border: Border.all(color: color.withOpacity(0.4)),
          ),
          child: Text(
            unit,
            style: TextStyle(
                color: color, fontWeight: FontWeight.bold, fontSize: 18),
          ),
        ),
        const SizedBox(height: 4),
        Text(label,
            style: TextStyle(
                color: Colors.white.withOpacity(0.5), fontSize: 11)),
      ],
    );
  }
}

class _SwapButton extends StatelessWidget {
  final VoidCallback onTap;
  const _SwapButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(50),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white.withOpacity(0.07),
          border:
              Border.all(color: Colors.white.withOpacity(0.15)),
        ),
        child: const Icon(Icons.swap_horiz,
            color: Colors.white70, size: 22),
      ),
    );
  }
}

class _ResultBanner extends StatelessWidget {
  final String text;
  const _ResultBanner({required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF5C6BC0).withOpacity(0.15),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
            color: const Color(0xFF5C6BC0).withOpacity(0.4)),
      ),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: const TextStyle(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.w700),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  final String text;
  const _ErrorBanner({required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.red.withOpacity(0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.red.withOpacity(0.4)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: Colors.redAccent, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text,
                style: const TextStyle(color: Colors.redAccent, fontSize: 13)),
          ),
        ],
      ),
    );
  }
}
