import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:flutter_tts/flutter_tts.dart';
import 'package:permission_handler/permission_handler.dart';

void main() {
  runApp(const KaiApp());
}

class KaiApp extends StatelessWidget {
  const KaiApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'KAI Assistant',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF0A0E17),
        primaryColor: const Color(0xFF00E5FF),
      ),
      home: const KaiHomeScreen(),
    );
  }
}

class KaiHomeScreen extends StatefulWidget {
  const KaiHomeScreen({super.key});

  @override
  State<KaiHomeScreen> createState() => _KaiHomeScreenState();
}

class _KaiHomeScreenState extends State<KaiHomeScreen>
    with SingleTickerProviderStateMixin {
  final String backendUrl = 'https://kai-backend-pweo.onrender.com/api/chat';

  final stt.SpeechToText _speech = stt.SpeechToText();
  final FlutterTts _flutterTts = FlutterTts();
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  bool _isListening = false;
  bool _isThinking = false;
  bool _isSpeaking = false;
  String _selectedLang = 'bn-IN'; // Default Bengali

  final List> _messages = [];
  late AnimationController _orbController;

  @override
  void initState() {
    super.initState();
    _orbController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);
    _initPermissionsAndTts();
  }

  Future<void> _initPermissionsAndTts() async {
    await Permission.microphone.request();
    await _flutterTts.setLanguage(_selectedLang);
    await _flutterTts.setSpeechRate(0.5);
    await _flutterTts.setPitch(1.0);

    _flutterTts.setStartHandler(() {
      if (mounted) setState(() => _isSpeaking = true);
    });
    _flutterTts.setCompletionHandler(() {
      if (mounted) setState(() => _isSpeaking = false);
    });
    _flutterTts.setCancelHandler(() {
      if (mounted) setState(() => _isSpeaking = false);
    });
  }

  Future<void> _toggleListening() async {
    if (_isSpeaking) {
      await _flutterTts.stop();
      setState(() => _isSpeaking = false);
    }

    if (!_isListening) {
      bool available = await _speech.initialize(
        onStatus: (status) {
          if (status == 'done' || status == 'notListening') {
            if (mounted) setState(() => _isListening = false);
          }
        },
        onError: (error) {
          if (mounted) setState(() => _isListening = false);
        },
      );

      if (available) {
        setState(() => _isListening = true);
        _speech.listen(
          localeId: _selectedLang,
          onResult: (result) {
            setState(() {
              _textController.text = result.recognizedWords;
            });
            if (result.finalResult && result.recognizedWords.trim().isNotEmpty) {
              _sendMessage(result.recognizedWords.trim());
            }
          },
        );
      }
    } else {
      await _speech.stop();
      setState(() => _isListening = false);
    }
  }

  Future<void> _sendMessage(String text) async {
    if (text.trim().isEmpty) return;

    _textController.clear();
    setState(() {
      _messages.add({'role': 'user', 'content': text});
      _isThinking = true;
      _isListening = false;
    });
    _scrollToBottom();

    try {
      final response = await http
          .post(
            Uri.parse(backendUrl),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'message': text,
              'history': _messages.take(_messages.length - 1).toList(),
              'language': _selectedLang,
            }),
          )
          .timeout(const Duration(seconds: 60));

      final data = jsonDecode(response.body);
      if (response.statusCode == 200 && data['reply'] != null) {
        String reply = data['reply'];
        setState(() {
          _messages.add({'role': 'assistant', 'content': reply});
          _isThinking = false;
        });
        _scrollToBottom();
        await _flutterTts.setLanguage(_selectedLang);
        await _flutterTts.speak(reply);
      } else {
        _showError(data['error'] ?? 'Server error');
      }
    } catch (e) {
      _showError('সার্ভার জেগে উঠছে, দয়া করে ৫ সেকেন্ড পর আবার চেষ্টা করুন।');
    }
  }

  void _showError(String msg) {
    setState(() {
      _messages.add({'role': 'assistant', 'content': '⚠️ $msg'});
      _isThinking = false;
    });
    _scrollToBottom();
  }

  void _scrollToBottom() {
    Future.delayed(const Duration(milliseconds: 150), () {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  void dispose() {
    _orbController.dispose();
    _textController.dispose();
    _scrollController.dispose();
    _flutterTts.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Color orbColor = _isListening
        ? const Color(0xFFFF2A85)
        : _isThinking
            ? const Color(0xFFFFB300)
            : _isSpeaking
                ? const Color(0xFF00E676)
                : const Color(0xFF00E5FF);

    String statusText = _isListening
        ? (_selectedLang == 'bn-IN' ? 'শুনছি...' : 'Listening...')
        : _isThinking
            ? (_selectedLang == 'bn-IN' ? 'KAI ভাবছে...' : 'Thinking...')
            : _isSpeaking
                ? (_selectedLang == 'bn-IN' ? 'KAI বলছে...' : 'Speaking...')
                : 'KAI READY';

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: const Row(
          children: [
            Icon(Icons.auto_awesome, color: Color(0xFF00E5FF)),
            SizedBox(width: 8),
            Text(
              'KAI',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                letterSpacing: 2,
                color: Colors.white,
              ),
            ),
          ],
        ),
        actions: [
          TextButton.icon(
            onPressed: () {
              setState(() {
                _selectedLang = _selectedLang == 'bn-IN' ? 'en-US' : 'bn-IN';
              });
            },
            icon: const Icon(Icons.language, color: Color(0xFF00E5FF), size: 18),
            label: Text(
              _selectedLang == 'bn-IN' ? 'বাংলা' : 'EN',
              style: const TextStyle(color: Color(0xFF00E5FF), fontWeight: FontWeight.bold),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline, color: Colors.white54),
            onPressed: () => setState(() => _messages.clear()),
          ),
        ],
      ),
      body: Column(
        children: [
          const SizedBox(height: 10),
          // Glowing AI Orb
          AnimatedBuilder(
            animation: _orbController,
            builder: (context, child) {
              double scale = 1.0 + (_orbController.value * 0.12);
              return Transform.scale(
                scale: scale,
                child: Container(
                  width: 90,
                  height: 90,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [orbColor, orbColor.withOpacity(0.1)],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: orbColor.withOpacity(0.5),
                        blurRadius: 25,
                        spreadRadius: 4,
                      ),
                    ],
                  ),
                  child: const Icon(Icons.graphic_eq, color: Colors.white, size: 40),
                ),
              );
            },
          ),
          const SizedBox(height: 8),
          Text(
            statusText,
            style: TextStyle(
              color: orbColor,
              fontSize: 13,
              fontWeight: FontWeight.w600,
              letterSpacing: 1.2,
            ),
          ),
          const Divider(color: Colors.white12, height: 24),
          // Chat History
          Expanded(
            child: _messages.isEmpty
                ? Center(
                    child: Text(
                      _selectedLang == 'bn-IN'
                          ? 'হ্যালো! আমি KAI। মাইক চেপে কথা বলুন।'
                          : 'Hello! I am KAI. Tap the mic to speak.',
                      style: const TextStyle(color: Colors.white54, fontSize: 15),
                    ),
                  )
                : ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    itemCount: _messages.length,
                    itemBuilder: (context, index) {
                      final msg = _messages[index];
                      final isUser = msg['role'] == 'user';
                      return Align(
                        alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
                        child: Container(
                          margin: const EdgeInsets.symmetric(vertical: 5),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          constraints: BoxConstraints(
                            maxWidth: MediaQuery.of(context).size.width * 0.78,
                          ),
                          decoration: BoxDecoration(
                            color: isUser
                                ? const Color(0xFF00E5FF).withOpacity(0.2)
                                : const Color(0xFF161D2F),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: isUser
                                  ? const Color(0xFF00E5FF).withOpacity(0.5)
                                  : Colors.white10,
                            ),
                          ),
                          child: Text(
                            msg['content'] ?? '',
                            style: const TextStyle(color: Colors.white, fontSize: 15, height: 1.4),
                          ),
                        ),
                      );
                    },
                  ),
          ),
          // Bottom Input & Mic Bar
          Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
            color: const Color(0xFF0E1320),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _textController,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      hintText: _selectedLang == 'bn-IN'
                          ? 'এখানে লিখুন...'
                          : 'Type a message...',
                      hintStyle: const TextStyle(color: Colors.white38),
                      filled: true,
                      fillColor: const Color(0xFF161D2F),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(25),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    onSubmitted: _sendMessage,
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  icon: const Icon(Icons.send, color: Color(0xFF00E5FF)),
                  onPressed: () => _sendMessage(_textController.text),
                ),
                GestureDetector(
                  onTap: _toggleListening,
                  child: CircleAvatar(
                    radius: 24,
                    backgroundColor: _isListening ? const Color(0xFFFF2A85) : const Color(0xFF00E5FF),
                    child: Icon(
                      _isListening ? Icons.stop : Icons.mic,
                      color: Colors.black,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
