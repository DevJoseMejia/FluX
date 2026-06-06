import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'history_service.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  List<Map<String, dynamic>> _historyData = [];
  bool _isLoading = true;

  final Color _bgNavy = const Color(0xFF0B1121);
  final Color _cardGray = const Color(0xFF151E2E);
  final Color _orangeAccent = const Color(0xFFF97316);
  final Color _textSecondary = const Color(0xFF94A3B8);
  final Color _borderColor = const Color(0xFF1E293B);

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    final data = await HistoryService.getHistory();
    setState(() {
      _historyData = data;
      _isLoading = false;
    });
  }

  Future<void> _clearAll() async {
    await HistoryService.clearHistory();
    _loadHistory();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bgNavy,
      appBar: AppBar(
        backgroundColor: _bgNavy,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: Text(
          'Historial de Cálculos',
          style: GoogleFonts.inter(fontWeight: FontWeight.w600, color: Colors.white),
        ),
        actions: [
          if (_historyData.isNotEmpty)
            TextButton.icon(
              onPressed: _clearAll,
              icon: const Icon(LucideIcons.trash2, size: 18, color: Colors.redAccent),
              label: Text('Limpiar', style: GoogleFonts.inter(color: Colors.redAccent)),
            ),
          const SizedBox(width: 16),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _historyData.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(LucideIcons.history, size: 64, color: _textSecondary.withOpacity(0.3)),
                      const SizedBox(height: 16),
                      Text(
                        'Tu historial está vacío',
                        style: GoogleFonts.inter(color: _textSecondary, fontSize: 18),
                      ),
                    ],
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(24),
                  itemCount: _historyData.length,
                  itemBuilder: (context, index) {
                    final item = _historyData[index];
                    return _buildHistoryCard(item);
                  },
                ),
    );
  }

  Widget _buildHistoryCard(Map<String, dynamic> item) {
    final DateTime date = DateTime.parse(item['timestamp']);
    final String dateString = "${date.day}/${date.month}/${date.year} - ${date.hour}:${date.minute.toString().padLeft(2, '0')}";

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          // ¡MAGIA DE NAVEGACIÓN!: Al tocar, regresamos la data a la pantalla anterior
          onTap: () => Navigator.pop(context, item), 
          borderRadius: BorderRadius.circular(12),
          child: Ink(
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
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: _borderColor,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        item['tipo'] ?? 'Desconocido',
                        style: GoogleFonts.inter(color: _textSecondary, fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                    ),
                    Text(
                      dateString,
                      style: GoogleFonts.inter(color: _textSecondary, fontSize: 12),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Text(
                  'f(x) = ${item['original']}',
                  style: GoogleFonts.ibmPlexMono(color: Colors.white, fontSize: 18),
                ),
                const SizedBox(height: 12),
                Text(
                  'f\'(x) = ${item['derivada']}',
                  style: GoogleFonts.ibmPlexMono(color: _orangeAccent, fontSize: 18, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}