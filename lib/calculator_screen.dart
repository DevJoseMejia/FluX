import 'dart:convert';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_generative_ai/google_generative_ai.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart' hide Parser;
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:math_expressions/math_expressions.dart';

// Importaciones para PDF
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import 'history_service.dart';
import 'history_screen.dart';

class CalculatorScreen extends StatefulWidget {
  const CalculatorScreen({super.key});

  @override
  State<CalculatorScreen> createState() => _CalculatorScreenState();
}

class _CalculatorScreenState extends State<CalculatorScreen> {
  final TextEditingController _functionController = TextEditingController();
  final FocusNode _inputFocusNode = FocusNode();

  // Estados de carga e interfaz
  bool _isLoading = false;
  Timer? _loadingTimer;
  int _loadingIndex = 0;
  final List<String> _loadingMessages = [
    'Analizando expresión matemática...',
    'Aplicando reglas de derivación...',
    'Estructurando procedimiento paso a paso...',
    'Calculando puntos para la gráfica...',
    'Finalizando reporte...',
  ];

  String _originalFunction = '';
  String _resultadoFinal = '';
  String _pasosProcedimiento = '';
  String _tipoFuncion = '';
  String _resumen = '';

  String _formatToVisualMath(String input) {
    return input
        .replaceAll('*', '·')
        .replaceAll('pi', 'π')
        .replaceAll('sqrt', '√')
        .replaceAll('^2', '²')
        .replaceAll('^3', '³')
        .replaceAll('sin', 'sen');
  }

  final Color _bgNavy = const Color(0xFF0B1121);
  final Color _cardGray = const Color(0xFF151E2E);
  final Color _blueElectric = const Color(0xFF3B82F6);
  final Color _orangeAccent = const Color(0xFFF97316);
  final Color _textSecondary = const Color(0xFF94A3B8);
  final Color _borderColor = const Color(0xFF1E293B);

  @override
  void dispose() {
    _functionController.dispose();
    _inputFocusNode.dispose();
    _loadingTimer?.cancel();
    super.dispose();
  }

  void _startLoadingAnimation() {
    _loadingIndex = 0;
    _loadingTimer = Timer.periodic(const Duration(milliseconds: 1200), (timer) {
      if (mounted) {
        setState(() {
          _loadingIndex = (_loadingIndex + 1) % _loadingMessages.length;
        });
      }
    });
  }

  void _stopLoadingAnimation() {
    _loadingTimer?.cancel();
  }

  void _insertText(String textToInsert, {int cursorOffset = 0}) {
    final text = _functionController.text;
    final selection = _functionController.selection;

    int start = selection.isValid ? selection.start : text.length;
    int end = selection.isValid ? selection.end : text.length;

    if (start < 0) start = text.length;
    if (end < 0) end = text.length;

    final newText = text.replaceRange(start, end, textToInsert);

    _functionController.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(
        offset: start + textToInsert.length + cursorOffset,
      ),
    );

    _inputFocusNode.requestFocus();
  }

  // Traductor Silencioso: Convierte símbolos visuales (√, ²) a formato máquina (sqrt, ^2)
  String _preprocessMath(String input) {
    return input
        .replaceAll('²', '^2')
        .replaceAll('√', 'sqrt')
        .replaceAll('π', 'pi')
        .replaceAll(')(', ')*(')
        // Multiplicación implícita avanzada (ej: 4x -> 4*x, 2√ -> 2*sqrt)
        .replaceAllMapped(
          RegExp(r'(\d)([a-zA-Zπ√\(])'),
          (Match m) => '${m[1]}*${m[2]}',
        )
        .toLowerCase();
  }

  List<FlSpot> _generateSpots(String expressionStr) {
    List<FlSpot> spots = [];
    try {
      Parser p = Parser();
      String safeExpr = _preprocessMath(expressionStr);

      Expression exp = p.parse(safeExpr);
      ContextModel cm = ContextModel();

      for (double x = -5; x <= 5; x += 0.2) {
        cm.bindVariable(Variable('x'), Number(x));
        double y = exp.evaluate(EvaluationType.REAL, cm);

        if (y.isFinite && !y.isNaN) {
          if (y > 50) y = 50.0;
          if (y < -50) y = -50.0;
          spots.add(FlSpot(x, y));
        }
      }
    } catch (e) {
      return [];
    }
    return spots;
  }

  Future<void> _calculateDerivative() async {
    final function = _functionController.text.trim();
    if (function.isEmpty) return;

    setState(() {
      _isLoading = true;
      _originalFunction = function;
      _resultadoFinal = '';
      _pasosProcedimiento = '';
    });

    _startLoadingAnimation();

    final apiKey = dotenv.env['GEMINI_API_KEY'];
    if (apiKey == null) {
      _stopLoadingAnimation();
      setState(() {
        _isLoading = false;
        _resultadoFinal = 'Error: API Key no encontrada';
      });
      return;
    }

    try {
      final model = GenerativeModel(
        model: 'gemini-3.1-flash-lite',
        apiKey: apiKey,
      );

      final machineFunction = _preprocessMath(function);

      final prompt =
          '''
      Calcula la derivada respecto a x de la función: $machineFunction.
      
      REGLAS ESTRICTAS DE FORMATO:
      1. Devuelve ÚNICAMENTE un objeto JSON válido.
      2. NO uses notación LaTeX. Usa texto matemático computacional (ej: 3*x^2 + 2*sin(x)).
      3. El JSON debe tener exactamente estas 4 llaves:
         "derivada": "el resultado final matemático evaluable computacionalmente",
         "pasos": "El procedimiento paso a paso en formato Markdown",
         "tipo": "Clasificación de la función",
         "resumen": "Una breve explicación conceptual"
      ''';

      final response = await model.generateContent([Content.text(prompt)]);
      final rawText = response.text ?? '{}';

      final cleanJsonString = rawText
          .replaceAll('```json', '')
          .replaceAll('```', '')
          .trim();
      final Map<String, dynamic> data = jsonDecode(cleanJsonString);

      setState(() {
        _resultadoFinal = data['derivada'] ?? 'Error';
        _pasosProcedimiento = data['pasos'] ?? '';
        _tipoFuncion = data['tipo'] ?? 'Desconocido';
        _resumen = data['resumen'] ?? 'Sin resumen';
      });

      if (_resultadoFinal != 'Error') {
        await HistoryService.saveRecord({
          'original': _originalFunction,
          'derivada': _resultadoFinal,
          'pasos': _pasosProcedimiento,
          'tipo': _tipoFuncion,
          'resumen': _resumen,
        });
      }
    } catch (e) {
      setState(() {
        _resultadoFinal = 'Error';
        _pasosProcedimiento = 'Ocurrió un error al procesar el resultado: $e';
      });
    } finally {
      _stopLoadingAnimation();
      setState(() {
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = MediaQuery.of(context).size.width > 800;

    return Scaffold(
      backgroundColor: _bgNavy,
      appBar: !isDesktop
          ? AppBar(
              backgroundColor: Colors.transparent,
              elevation: 0,
              iconTheme: const IconThemeData(color: Colors.white),
              centerTitle: true,
              title: Image.asset('assets/logofluX.png', height: 30),
            )
          : null,
      drawer: !isDesktop
          ? Drawer(
              backgroundColor: _cardGray,
              child: _buildSidebar(context, isMobile: true),
            )
          : null,
      body: Row(
        children: [
          if (isDesktop) _buildSidebar(context),
          Expanded(
            child: SafeArea(
              child: SingleChildScrollView(
                padding: EdgeInsets.all(isDesktop ? 40.0 : 20.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '¿Qué derivada deseas resolver hoy?',
                      style: GoogleFonts.inter(
                        fontSize: isDesktop ? 28 : 22,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                        letterSpacing: -0.5,
                      ),
                    ),
                    const SizedBox(height: 24),
                    _buildInputArea(),
                    const SizedBox(height: 40),
                    _buildDashboardGrid(isDesktop),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSidebar(BuildContext context, {bool isMobile = false}) {
    return Container(
      width: isMobile ? double.infinity : 280,
      decoration: BoxDecoration(
        color: _cardGray,
        border: Border(right: BorderSide(color: _borderColor)),
      ),
      padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Image.asset('assets/logofluX.png', width: 45, height: 45),
              const SizedBox(width: 12),
              Text(
                'DERIVATIVE\nSTUDIO',
                style: GoogleFonts.inter(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.2,
                  color: Colors.white,
                  height: 1.2,
                ),
              ),
            ],
          ),
          const SizedBox(height: 48),
          _buildNavItem(context, LucideIcons.home, 'Inicio', isActive: true),
          _buildNavItem(context, LucideIcons.history, 'Historial'),
          const Spacer(),
          _buildNavItem(
            context,
            LucideIcons.download,
            'Exportar',
            isAction: true,
          ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }

  Widget _buildNavItem(
    BuildContext context,
    IconData icon,
    String title, {
    bool isActive = false,
    bool isAction = false,
    bool isMobile = false,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: isActive ? _blueElectric.withOpacity(0.1) : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
      ),
      child: ListTile(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        leading: Icon(
          icon,
          color: isActive
              ? _blueElectric
              : (isAction ? Colors.white : _textSecondary),
          size: 20,
        ),
        title: Text(
          title,
          style: GoogleFonts.inter(
            color: isActive
                ? _blueElectric
                : (isAction ? Colors.white : _textSecondary),
            fontWeight: isActive ? FontWeight.w600 : FontWeight.w500,
            fontSize: 15,
          ),
        ),
        onTap: () async {
          if (isMobile && Scaffold.of(context).isDrawerOpen)
            Navigator.pop(context);

          if (title == 'Historial') {
            final selectedRecord = await Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const HistoryScreen()),
            );
            if (selectedRecord != null &&
                selectedRecord is Map<String, dynamic>) {
              setState(() {
                _originalFunction = selectedRecord['original'] ?? '';
                _resultadoFinal = selectedRecord['derivada'] ?? '';
                _pasosProcedimiento = selectedRecord['pasos'] ?? '';
                _tipoFuncion = selectedRecord['tipo'] ?? '';
                _resumen = selectedRecord['resumen'] ?? '';
                _functionController.text = _originalFunction;
              });
            }
          } else if (title == 'Exportar') {
            _showExportDialog();
          }
        },
      ),
    );
  }

  Widget _buildMathToolsBar() {
    final keys = [
      {'label': 'sen', 'insert': 'sin()', 'offset': -1},
      {'label': 'cos', 'insert': 'cos()', 'offset': -1},
      {'label': 'tan', 'insert': 'tan()', 'offset': -1},
      {'label': 'ln', 'insert': 'ln()', 'offset': -1},
      {'label': 'e', 'insert': 'e', 'offset': 0},
      {'label': 'π', 'insert': 'π', 'offset': 0}, // Insertamos símbolo real
      {'label': 'x²', 'insert': '²', 'offset': 0}, // Exponente cuadrado literal
      {
        'label': 'xⁿ',
        'insert': '^()',
        'offset': -1,
      }, // Espacio para exponentes complejos
      {
        'label': '√',
        'insert': '√()',
        'offset': -1,
      }, // Raíz cuadrada real literal
      {'label': '(', 'insert': '()', 'offset': -1},
      {'label': ')', 'insert': ')', 'offset': 0},
    ];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      decoration: BoxDecoration(
        color: _bgNavy.withOpacity(0.3),
        border: Border(top: BorderSide(color: _borderColor)),
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 12,
        children: keys.map((k) {
          return Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () => _insertText(
                k['insert'] as String,
                cursorOffset: k['offset'] as int,
              ),
              borderRadius: BorderRadius.circular(8),
              child: Ink(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: _cardGray,
                  border: Border.all(color: _borderColor),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  k['label'] as String,
                  style: GoogleFonts.ibmPlexMono(
                    color: _blueElectric,
                    fontWeight: FontWeight.w600,
                    fontSize: 16,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildInputArea() {
    return Container(
      decoration: BoxDecoration(
        color: _cardGray,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _borderColor, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.2),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(24.0),
            child: Row(
              children: [
                Text(
                  'f(x) = ',
                  style: GoogleFonts.ibmPlexMono(
                    fontSize: 24,
                    color: _textSecondary,
                  ),
                ),
                Expanded(
                  child: TextField(
                    controller: _functionController,
                    focusNode: _inputFocusNode,
                    style: GoogleFonts.ibmPlexMono(
                      fontSize: 24,
                      color: Colors.white,
                    ),
                    decoration: InputDecoration(
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: EdgeInsets.zero,
                      hintText: '√(x²) + 4π',
                      hintStyle: GoogleFonts.ibmPlexMono(
                        color: _textSecondary.withOpacity(0.3),
                      ),
                    ),
                    onSubmitted: (_) => _calculateDerivative(),
                  ),
                ),
              ],
            ),
          ),
          _buildMathToolsBar(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: _borderColor)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Derivar respecto a x',
                  style: GoogleFonts.inter(color: _textSecondary, fontSize: 14),
                ),
                Row(
                  children: [
                    TextButton(
                      onPressed: () => _functionController.clear(),
                      child: Text(
                        'Limpiar',
                        style: GoogleFonts.inter(color: _textSecondary),
                      ),
                    ),
                    const SizedBox(width: 16),
                    ElevatedButton(
                      onPressed: _isLoading ? null : _calculateDerivative,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _blueElectric,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 16,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        elevation: 0,
                      ),
                      child: _isLoading
                          ? const SizedBox(
                              height: 16,
                              width: 16,
                              child: CircularProgressIndicator(
                                color: Colors.white,
                                strokeWidth: 2,
                              ),
                            )
                          : Row(
                              children: [
                                Text(
                                  'Derivar',
                                  style: GoogleFonts.inter(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                const Icon(LucideIcons.arrowRight, size: 16),
                              ],
                            ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDashboardGrid(bool isDesktop) {
    if (_isLoading) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(60.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const CircularProgressIndicator(
                color: Color(0xFF3B82F6),
                strokeWidth: 3,
              ),
              const SizedBox(height: 32),
              // Animación de Texto de Carga Dinámico
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 300),
                transitionBuilder: (Widget child, Animation<double> animation) {
                  return FadeTransition(opacity: animation, child: child);
                },
                child: Text(
                  _loadingMessages[_loadingIndex],
                  key: ValueKey<int>(_loadingIndex),
                  style: GoogleFonts.inter(
                    color: _blueElectric,
                    fontSize: 18,
                    fontWeight: FontWeight.w500,
                    letterSpacing: 0.5,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (_resultadoFinal.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Flex(
          direction: isDesktop ? Axis.horizontal : Axis.vertical,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: isDesktop ? 2 : 0,
              child: Column(
                children: [
                  Flex(
                    direction: isDesktop ? Axis.horizontal : Axis.vertical,
                    children: [
                      Expanded(
                        flex: isDesktop ? 1 : 0,
                        child: SizedBox(
                          width: double.infinity,
                          child: _buildDataCard(
                            'Función Original',
                            'f(x) = ${_formatToVisualMath(_originalFunction)}',
                            Colors.white,
                          ),
                        ),
                      ),
                      SizedBox(
                        width: isDesktop ? 16 : 0,
                        height: isDesktop ? 0 : 16,
                      ),
                      Expanded(
                        flex: isDesktop ? 1 : 0,
                        child: SizedBox(
                          width: double.infinity,
                          child: _buildDataCard(
                            'Derivada Resultante',
                            'f\'(x) = ${_formatToVisualMath(_resultadoFinal)}',
                            _orangeAccent,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _buildInteractiveGraph(),
                ],
              ),
            ),
            SizedBox(width: isDesktop ? 16 : 0, height: isDesktop ? 0 : 16),
            Expanded(
              flex: isDesktop ? 1 : 0,
              child: Column(
                children: [
                  _buildSideCard(
                    'Clasificación',
                    _tipoFuncion,
                    LucideIcons.tags,
                  ),
                  const SizedBox(height: 16),
                  _buildSideCard(
                    'Resumen Metodológico',
                    _resumen,
                    LucideIcons.info,
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        _buildStepByStepCard(),
      ],
    );
  }

  Widget _buildDataCard(String label, String mathText, Color mathColor) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: _cardGray,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: GoogleFonts.inter(
              color: _textSecondary,
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            mathText,
            style: GoogleFonts.ibmPlexMono(
              color: mathColor,
              fontSize: 20,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSideCard(String title, String content, IconData icon) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: _cardGray,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: _textSecondary, size: 16),
              const SizedBox(width: 8),
              Text(
                title,
                style: GoogleFonts.inter(
                  color: _textSecondary,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            content,
            style: GoogleFonts.inter(
              color: Colors.white,
              fontSize: 15,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInteractiveGraph() {
    List<FlSpot> originalSpots = _generateSpots(_originalFunction);
    List<FlSpot> derivativeSpots = _generateSpots(_resultadoFinal);

    return Container(
      height: 350,
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: _cardGray,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              _buildLegendItem('f(x)', _blueElectric),
              const SizedBox(width: 16),
              _buildLegendItem('f\'(x)', _orangeAccent),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: LineChart(
              LineChartData(
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: true,
                  getDrawingHorizontalLine: (value) =>
                      FlLine(color: _borderColor, strokeWidth: 1),
                  getDrawingVerticalLine: (value) =>
                      FlLine(color: _borderColor, strokeWidth: 1),
                ),
                titlesData: FlTitlesData(
                  show: true,
                  rightTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  topTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 30,
                      interval: 1,
                      getTitlesWidget: (value, meta) => Text(
                        value.toInt().toString(),
                        style: GoogleFonts.inter(
                          color: _textSecondary,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      interval: 10,
                      reservedSize: 42,
                      getTitlesWidget: (value, meta) => Text(
                        value.toInt().toString(),
                        style: GoogleFonts.inter(
                          color: _textSecondary,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ),
                ),
                borderData: FlBorderData(
                  show: true,
                  border: Border.all(color: _borderColor),
                ),
                minX: -5,
                maxX: 5,
                minY: -50,
                maxY: 50,
                lineBarsData: [
                  LineChartBarData(
                    spots: originalSpots,
                    isCurved: true,
                    color: _blueElectric,
                    barWidth: 3,
                    isStrokeCapRound: true,
                    dotData: const FlDotData(show: false),
                  ),
                  LineChartBarData(
                    spots: derivativeSpots,
                    isCurved: true,
                    color: _orangeAccent,
                    barWidth: 3,
                    isStrokeCapRound: true,
                    dotData: const FlDotData(show: false),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLegendItem(String label, Color color) {
    return Row(
      children: [
        Container(
          width: 12,
          height: 4,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          label,
          style: GoogleFonts.ibmPlexMono(color: Colors.white, fontSize: 14),
        ),
      ],
    );
  }

  Widget _buildStepByStepCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: _cardGray,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                LucideIcons.listOrdered,
                color: Color(0xFF3B82F6),
                size: 20,
              ),
              const SizedBox(width: 12),
              Text(
                'Pasos Detallados',
                style: GoogleFonts.inter(
                  fontSize: 18,
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          MarkdownBody(
            data: _pasosProcedimiento,
            styleSheet: MarkdownStyleSheet(
              p: GoogleFonts.inter(
                color: const Color(0xFFE2E8F0),
                fontSize: 16,
                height: 1.6,
              ),
              listBullet: const TextStyle(color: Color(0xFF3B82F6)),
            ),
          ),
        ],
      ),
    );
  }

  void _showExportDialog() {
    if (_resultadoFinal.isEmpty || _resultadoFinal == 'Error') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Realiza un cálculo primero para exportar.'),
        ),
      );
      return;
    }

    bool expOriginal = true;
    bool expGraph = true;
    bool expSummary = true;
    bool expSteps = true;

    showDialog(
      context: context,
      builder: (BuildContext dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            backgroundColor: _bgNavy,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: _borderColor),
            ),
            title: Text(
              'Exportar Reporte',
              style: GoogleFonts.inter(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Selecciona los módulos a incluir en el documento PDF:',
                  style: GoogleFonts.inter(color: _textSecondary),
                ),
                const SizedBox(height: 16),
                CheckboxListTile(
                  title: Text(
                    'Función y Resultado',
                    style: GoogleFonts.inter(color: Colors.white),
                  ),
                  value: expOriginal,
                  activeColor: _blueElectric,
                  onChanged: (val) =>
                      setDialogState(() => expOriginal = val ?? true),
                ),
                CheckboxListTile(
                  title: Text(
                    'Gráfica Interactiva',
                    style: GoogleFonts.inter(color: Colors.white),
                  ),
                  value: expGraph,
                  activeColor: _blueElectric,
                  onChanged: (val) =>
                      setDialogState(() => expGraph = val ?? true),
                ),
                CheckboxListTile(
                  title: Text(
                    'Resumen y Clasificación',
                    style: GoogleFonts.inter(color: Colors.white),
                  ),
                  value: expSummary,
                  activeColor: _blueElectric,
                  onChanged: (val) =>
                      setDialogState(() => expSummary = val ?? true),
                ),
                CheckboxListTile(
                  title: Text(
                    'Pasos Detallados',
                    style: GoogleFonts.inter(color: Colors.white),
                  ),
                  value: expSteps,
                  activeColor: _blueElectric,
                  onChanged: (val) =>
                      setDialogState(() => expSteps = val ?? true),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: Text(
                  'Cancelar',
                  style: GoogleFonts.inter(color: _textSecondary),
                ),
              ),
              ElevatedButton.icon(
                onPressed: () {
                  Navigator.pop(dialogContext);
                  _generateAndPrintPdf(
                    expOriginal,
                    expGraph,
                    expSummary,
                    expSteps,
                  );
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: _blueElectric,
                  foregroundColor: Colors.white,
                ),
                icon: const Icon(LucideIcons.printer, size: 16),
                label: const Text('Generar PDF'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _generateAndPrintPdf(
    bool incOriginal,
    bool incGraph,
    bool incSummary,
    bool incSteps,
  ) async {
    final pdf = pw.Document();

    pw.Chart? pdfChart;
    if (incGraph) {
      List<FlSpot> uiOriginalSpots = _generateSpots(_originalFunction);
      List<FlSpot> uiDerivSpots = _generateSpots(_resultadoFinal);

      final originalDataset = pw.LineDataSet(
        legend: 'f(x)',
        drawSurface: false,
        color: PdfColor.fromHex('#3B82F6'),
        data: uiOriginalSpots.map((s) => pw.PointChartValue(s.x, s.y)).toList(),
      );

      final derivDataset = pw.LineDataSet(
        legend: "f'(x)",
        drawSurface: false,
        color: PdfColor.fromHex('#F97316'),
        data: uiDerivSpots.map((s) => pw.PointChartValue(s.x, s.y)).toList(),
      );

      pdfChart = pw.Chart(
        left: pw.ChartLegend(),
        grid: pw.CartesianGrid(
          xAxis: pw.FixedAxis(const <num>[
            -5,
            -4,
            -3,
            -2,
            -1,
            0,
            1,
            2,
            3,
            4,
            5,
          ]),
          yAxis: pw.FixedAxis(const <num>[
            -50,
            -40,
            -30,
            -20,
            -10,
            0,
            10,
            20,
            30,
            40,
            50,
          ]),
        ),
        datasets: [originalDataset, derivDataset],
      );
    }

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(40),
        build: (pw.Context pdfContext) {
          return [
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'FluX | Derivative Studio',
                      style: pw.TextStyle(
                        fontSize: 24,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColor.fromHex('#1E3A8A'),
                      ),
                    ),
                    pw.Text(
                      'Reporte de Analisis Matematico',
                      style: const pw.TextStyle(
                        fontSize: 14,
                        color: PdfColors.grey700,
                      ),
                    ),
                  ],
                ),
                pw.Text(
                  DateTime.now().toString().split(' ')[0],
                  style: const pw.TextStyle(
                    fontSize: 12,
                    color: PdfColors.grey600,
                  ),
                ),
              ],
            ),
            pw.SizedBox(height: 30),
            pw.Divider(),
            pw.SizedBox(height: 20),

            if (incOriginal) ...[
              pw.Text(
                '1. Solucion Analitica',
                style: pw.TextStyle(
                  fontSize: 18,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.SizedBox(height: 10),
              pw.Container(
                padding: const pw.EdgeInsets.all(15),
                decoration: const pw.BoxDecoration(
                  color: PdfColors.grey100,
                  borderRadius: pw.BorderRadius.all(pw.Radius.circular(8)),
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'Funcion Original: f(x) = $_originalFunction',
                      style: const pw.TextStyle(fontSize: 16),
                    ),
                    pw.SizedBox(height: 8),
                    pw.Text(
                      "Derivada Resultante: f'(x) = $_resultadoFinal",
                      style: pw.TextStyle(
                        fontSize: 16,
                        color: PdfColor.fromHex('#1E3A8A'),
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              pw.SizedBox(height: 25),
            ],

            if (incSummary) ...[
              pw.Text(
                '2. Clasificacion y Resumen',
                style: pw.TextStyle(
                  fontSize: 18,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.SizedBox(height: 10),
              pw.Text(
                'Tipo de Funcion: $_tipoFuncion',
                style: const pw.TextStyle(fontSize: 14),
              ),
              pw.SizedBox(height: 8),
              pw.Text(
                'Resumen: $_resumen',
                style: const pw.TextStyle(fontSize: 14),
              ),
              pw.SizedBox(height: 25),
            ],

            if (incGraph && pdfChart != null) ...[
              pw.Text(
                '3. Analisis Grafico',
                style: pw.TextStyle(
                  fontSize: 18,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.SizedBox(height: 10),
              pw.Container(height: 250, child: pdfChart),
              pw.SizedBox(height: 25),
            ],

            if (incSteps) ...[
              pw.Text(
                '4. Procedimiento Paso a Paso',
                style: pw.TextStyle(
                  fontSize: 18,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.SizedBox(height: 10),
              pw.Text(
                _pasosProcedimiento,
                style: const pw.TextStyle(fontSize: 12, lineSpacing: 2),
              ),
            ],
          ];
        },
      ),
    );

    await Printing.layoutPdf(
      onLayout: (PdfPageFormat format) async => pdf.save(),
      name: 'Reporte_Derivada.pdf',
    );
  }
}
