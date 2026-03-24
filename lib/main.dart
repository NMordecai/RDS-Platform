import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'dart:io';
import 'package:rds_platform/firebase_options.dart';

final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
    FlutterLocalNotificationsPlugin();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  
  await Hive.initFlutter();
  await Hive.openBox('userBox');
  await Hive.openBox('projectBox');
  await Hive.openBox('feedbackBox');
  await Hive.openBox('offlineFeedbackBox');

  final projectBox = Hive.box('projectBox');
  if (projectBox.isEmpty) {
    _seedProjects(projectBox);
  }

  const AndroidInitializationSettings initializationSettingsAndroid =
      AndroidInitializationSettings('@mipmap/ic_launcher');
  final DarwinInitializationSettings initializationSettingsIOS =
      DarwinInitializationSettings();
  final InitializationSettings initializationSettings = InitializationSettings(
    android: initializationSettingsAndroid,
    iOS: initializationSettingsIOS,
  );
  await flutterLocalNotificationsPlugin.initialize(initializationSettings);

  runApp(const RDSPlatform());
}

class RDSPlatform extends StatefulWidget {
  const RDSPlatform({super.key});
  
  @override
  State<RDSPlatform> createState() => _RDSPlatformState();
}

class _RDSPlatformState extends State<RDSPlatform> {
  Locale _locale = const Locale('en');

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'RDS Platform',
      locale: _locale,
      supportedLocales: const [
        Locale('en', ''),
        Locale('rw', ''),
      ],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF00A170),
          brightness: Brightness.light,
        ),
      ),
      home: const RoleSelectorPage(),
    );
  }
}

class AuthService {
  static final _userBox = Hive.box('userBox');
  
  static String? register(String id, String pin, String role) {
    if (id.length < 5) return "ID too short";
    if (_userBox.containsKey(id)) return "User already exists";
    _userBox.put(id, {'pin': pin, 'role': role});
    return null;
  }
  
  static Map? login(String id, String pin) {
    var user = _userBox.get(id);
    if (user != null && user['pin'].toString() == pin) return user;
    return null;
  }
  
  static void logout() {
    _userBox.clear();
  }
  
  static String? getCurrentUserId() {
    return _userBox.keys.firstOrNull?.toString();
  }
}

class NotificationService {
  static Future<void> showNotification(String title, String body) async {
    const AndroidNotificationDetails androidPlatformChannelSpecifics =
        AndroidNotificationDetails(
      'rds_channel',
      'RDS Notifications',
      channelDescription: 'Notifications for feedback replies',
      importance: Importance.high,
      priority: Priority.high,
    );
    const NotificationDetails platformChannelSpecifics =
        NotificationDetails(android: androidPlatformChannelSpecifics);
    await flutterLocalNotificationsPlugin.show(
      0,
      title,
      body,
      platformChannelSpecifics,
    );
  }
}

class RoleSelectorPage extends StatelessWidget {
  const RoleSelectorPage({super.key});
  
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF00A170), Colors.black87],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.security_update_good, size: 80, color: Colors.white),
            const SizedBox(height: 20),
            const Text(
              "RDS PLATFORM",
              style: TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.bold, letterSpacing: 2),
            ),
            const SizedBox(height: 8),
            const Text(
              "Rwanda Digital Solidarity",
              style: TextStyle(color: Colors.white70, fontSize: 14),
            ),
            const SizedBox(height: 40),
            _buildButton(context, "CITIZEN PORTAL", Colors.blue, const AuthPage(isCitizen: true)),
            const SizedBox(height: 15),
            _buildButton(context, "GOVERNMENT PORTAL", Colors.orange, const AuthPage(isCitizen: false)),
          ],
        ),
      ),
    );
  }
  
  Widget _buildButton(BuildContext context, String text, Color color, Widget page) {
    return ElevatedButton(
      style: ElevatedButton.styleFrom(
        backgroundColor: color,
        foregroundColor: Colors.white,
        minimumSize: const Size(280, 55),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
      ),
      onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (context) => page)),
      child: Text(text, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
    );
  }
}

class AuthPage extends StatefulWidget {
  final bool isCitizen;
  const AuthPage({super.key, required this.isCitizen});
  
  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  bool isLogin = true;
  final _idController = TextEditingController();
  final _pinController = TextEditingController();

  void _submit() {
    if (isLogin) {
      var user = AuthService.login(_idController.text, _pinController.text);
      if (user != null) {
        Widget target = user['role'] == 'citizen' ? const CitizenDashboard() : const AdminDashboard();
        Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => target));
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Invalid Credentials"), backgroundColor: Colors.red),
        );
      }
    } else {
      String role = widget.isCitizen ? 'citizen' : 'admin';
      String? error = AuthService.register(_idController.text, _pinController.text, role);
      if (error == null) {
        setState(() => isLogin = true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Success! Please Login."), backgroundColor: Colors.green),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error), backgroundColor: Colors.red),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(isLogin ? "Login" : "Sign Up"),
        backgroundColor: widget.isCitizen ? Colors.blue : Colors.orange,
      ),
      body: Padding(
        padding: const EdgeInsets.all(25),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            TextField(
              controller: _idController,
              decoration: InputDecoration(
                labelText: widget.isCitizen ? "National ID" : "Official Code",
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                prefixIcon: Icon(widget.isCitizen ? Icons.badge : Icons.admin_panel_settings),
              ),
            ),
            const SizedBox(height: 20),
            TextField(
              controller: _pinController,
              decoration: const InputDecoration(
                labelText: "PIN",
                border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
                prefixIcon: Icon(Icons.lock),
              ),
              obscureText: true,
            ),
            const SizedBox(height: 30),
            ElevatedButton(
              onPressed: _submit,
              style: ElevatedButton.styleFrom(
                minimumSize: const Size(double.infinity, 50),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: Text(isLogin ? "LOG IN" : "REGISTER", style: const TextStyle(fontSize: 16)),
            ),
            const SizedBox(height: 15),
            TextButton(
              onPressed: () => setState(() => isLogin = !isLogin),
              child: Text(isLogin ? "Create new account" : "Back to Login"),
            ),
          ],
        ),
      ),
    );
  }
}

class AdminDashboard extends StatefulWidget {
  const AdminDashboard({super.key});
  
  @override
  State<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends State<AdminDashboard> {
  int _selectedIndex = 0;
  
  final List<Widget> _pages = [
    const AdminFeedbackPage(),
    const AdminAnalyticsPage(),
    const AdminProjectsPage(),
    const AdminUsersPage(),
  ];
  
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Gov Admin Portal"),
        backgroundColor: Colors.orange,
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () {
              AuthService.logout();
              Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => const RoleSelectorPage()));
            },
          ),
        ],
      ),
      body: _pages[_selectedIndex],
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _selectedIndex,
        onTap: (index) => setState(() => _selectedIndex = index),
        type: BottomNavigationBarType.fixed,
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.feedback), label: 'Feedback'),
          BottomNavigationBarItem(icon: Icon(Icons.analytics), label: 'Analytics'),
          BottomNavigationBarItem(icon: Icon(Icons.build), label: 'Projects'),
          BottomNavigationBarItem(icon: Icon(Icons.people), label: 'Users'),
        ],
      ),
    );
  }
}

class AdminFeedbackPage extends StatelessWidget {
  const AdminFeedbackPage({super.key});

  void _replyDialog(BuildContext context, String docId) {
    final replyController = TextEditingController();
    
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text("Admin Reply"),
          content: TextField(
            controller: replyController,
            decoration: const InputDecoration(
              hintText: "Enter your response...",
              border: OutlineInputBorder(),
            ),
            maxLines: 3,
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text("Cancel")),
            ElevatedButton(
              onPressed: () async {
                await FirebaseFirestore.instance
                    .collection('citizen_feedback')
                    .doc(docId)
                    .update({'reply': replyController.text});
                await NotificationService.showNotification(
                  "New Reply",
                  "Your feedback has received a response!",
                );
                if (context.mounted) Navigator.pop(context);
              },
              child: const Text("Send Reply"),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder(
      stream: FirebaseFirestore.instance.collection('citizen_feedback').orderBy('date', descending: true).snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
          return const Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.feedback_outlined, size: 64, color: Colors.grey),
                SizedBox(height: 16),
                Text("No feedback yet"),
              ],
            ),
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: snapshot.data!.docs.length,
          itemBuilder: (context, index) {
            var doc = snapshot.data!.docs[index];
            var data = doc.data();
            return Card(
              margin: const EdgeInsets.only(bottom: 12),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 50,
                          height: 50,
                          decoration: BoxDecoration(color: Colors.orange.shade100, borderRadius: BorderRadius.circular(8)),
                          child: (data['imageUrl'] != null && data['imageUrl'].toString().isNotEmpty)
                              ? ClipRRect(
                                  borderRadius: BorderRadius.circular(8),
                                  child: Image.network(
                                    data['imageUrl'],
                                    fit: BoxFit.cover,
                                    errorBuilder: (context, error, stackTrace) => const Icon(Icons.image, size: 30),
                                  ),
                                )
                              : const Icon(Icons.feedback, size: 30),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(data['project'] ?? 'Unknown Project', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                              const SizedBox(height: 4),
                              Text(data['feedback'] ?? '', style: const TextStyle(fontSize: 14), maxLines: 2, overflow: TextOverflow.ellipsis),
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  const Icon(Icons.star, size: 12, color: Colors.amber),
                                  const SizedBox(width: 4),
                                  Text(data['rating'] != null ? '${data['rating']}/5' : 'Not rated', style: const TextStyle(fontSize: 10)),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (data['reply'] != null && data['reply'].toString().isNotEmpty) ...[
                      const Divider(),
                      Row(children: [
                        const Icon(Icons.reply, size: 16, color: Colors.green),
                        const SizedBox(width: 8),
                        Expanded(child: Text(data['reply'].toString(), style: const TextStyle(fontSize: 12, color: Colors.green))),
                      ]),
                    ],
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.bottomRight,
                      child: TextButton(onPressed: () => _replyDialog(context, doc.id), child: const Text("Reply")),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class AdminAnalyticsPage extends StatelessWidget {
  const AdminAnalyticsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder(
      stream: FirebaseFirestore.instance.collection('citizen_feedback').snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        
        int totalFeedback = snapshot.data!.docs.length;
        int respondedFeedback = snapshot.data!.docs.where((doc) => doc['reply'] != null).length;
        double responseRate = totalFeedback > 0 ? respondedFeedback / totalFeedback : 0;
        
        Map<String, int> projectCounts = {};
        for (var doc in snapshot.data!.docs) {
          String project = doc['project'] ?? 'Unknown';
          projectCounts[project] = (projectCounts[project] ?? 0) + 1;
        }
        
        if (projectCounts.isEmpty) {
          return const Center(child: Text("No feedback data yet"));
        }
        
        return SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text("Feedback Analytics", style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
              const SizedBox(height: 20),
              
              Row(
                children: [
                  Expanded(
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          children: [
                            const Text("Total Feedback", style: TextStyle(fontSize: 12)),
                            Text("$totalFeedback", style: const TextStyle(fontSize: 32, fontWeight: FontWeight.bold, color: Colors.orange)),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          children: [
                            const Text("Responded", style: TextStyle(fontSize: 12)),
                            Text("$respondedFeedback", style: const TextStyle(fontSize: 32, fontWeight: FontWeight.bold, color: Colors.green)),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          children: [
                            const Text("Response Rate", style: TextStyle(fontSize: 12)),
                            Text("${(responseRate * 100).toInt()}%", style: const TextStyle(fontSize: 32, fontWeight: FontWeight.bold, color: Colors.blue)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              
              const Text("Feedback by Project", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              SizedBox(
                height: 300,
                child: BarChart(
                  BarChartData(
                    alignment: BarChartAlignment.spaceAround,
                    maxY: (projectCounts.values.reduce((a, b) => a > b ? a : b) + 1).toDouble(),
                    titlesData: FlTitlesData(
                      leftTitles: AxisTitles(
                        sideTitles: SideTitles(showTitles: true, reservedSize: 30),
                      ),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          getTitlesWidget: (value, meta) {
                            int index = value.toInt();
                            List<String> keys = projectCounts.keys.toList();
                            if (index >= keys.length) return const Text('');
                            return Text(keys[index], style: const TextStyle(fontSize: 10));
                          },
                        ),
                      ),
                    ),
                    barGroups: projectCounts.entries.map((entry) {
                      int index = projectCounts.keys.toList().indexOf(entry.key);
                      return BarChartGroupData(
                        x: index,
                        barRods: [
                          BarChartRodData(
                            toY: entry.value.toDouble(),
                            color: Colors.orange,
                            width: 30,
                          ),
                        ],
                      );
                    }).toList(),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class AdminProjectsPage extends StatefulWidget {
  const AdminProjectsPage({super.key});
  
  @override
  State<AdminProjectsPage> createState() => _AdminProjectsPageState();
}

class _AdminProjectsPageState extends State<AdminProjectsPage> {
  final _projectBox = Hive.box('projectBox');
  final _titleController = TextEditingController();
  final _locationController = TextEditingController();
  final _progressController = TextEditingController();
  String? _imageUrl;
  bool _isUploading = false;

  Future<void> _uploadImage() async {
    final picker = ImagePicker();
    final XFile? image = await picker.pickImage(source: ImageSource.gallery);
    if (image == null) return;
    
    setState(() => _isUploading = true);
    
    try {
      String fileName = 'project_${DateTime.now().millisecondsSinceEpoch}.jpg';
      Reference ref = FirebaseStorage.instance.ref().child('project_images').child(fileName);
      await ref.putFile(File(image.path));
      String url = await ref.getDownloadURL();
      setState(() => _imageUrl = url);
    } catch (e) {
      debugPrint("Upload Error: $e");
    } finally {
      setState(() => _isUploading = false);
    }
  }

  void _addProject() {
    if (_titleController.text.isEmpty || _locationController.text.isEmpty) return;
    
    _projectBox.add({
      'title': _titleController.text,
      'location': _locationController.text,
      'progress': double.tryParse(_progressController.text) ?? 0.0,
      'imageUrl': _imageUrl,
    });
    
    _titleController.clear();
    _locationController.clear();
    _progressController.clear();
    setState(() => _imageUrl = null);
    
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text("Project added!"), backgroundColor: Colors.green),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  const Text("Add New Project", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 12),
                  TextField(controller: _titleController, decoration: const InputDecoration(labelText: "Project Name")),
                  TextField(controller: _locationController, decoration: const InputDecoration(labelText: "Location")),
                  TextField(controller: _progressController, decoration: const InputDecoration(labelText: "Progress (0-1)"), keyboardType: TextInputType.number),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      ElevatedButton(
                        onPressed: _isUploading ? null : _uploadImage,
                        child: _isUploading ? const CircularProgressIndicator() : const Text("Upload Image"),
                      ),
                      const SizedBox(width: 12),
                      if (_imageUrl != null) const Icon(Icons.check_circle, color: Colors.green),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton(onPressed: _addProject, child: const Text("Add Project")),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          const Text("Existing Projects", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          Expanded(
            child: ValueListenableBuilder(
              valueListenable: _projectBox.listenable(),
              builder: (context, box, _) {
                return ListView.builder(
                  itemCount: box.length,
                  itemBuilder: (context, index) {
                    final project = box.getAt(index);
                    return Card(
                      child: ListTile(
                        leading: (project['imageUrl'] != null && project['imageUrl'].toString().isNotEmpty)
                            ? Image.network(project['imageUrl'], width: 50, height: 50, fit: BoxFit.cover)
                            : const Icon(Icons.image),
                        title: Text(project['title']),
                        subtitle: Text("${project['location']} - ${(project['progress'] * 100).toInt()}%"),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class AdminUsersPage extends StatelessWidget {
  const AdminUsersPage({super.key});

  @override
  Widget build(BuildContext context) {
    final userBox = Hive.box('userBox');
    
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: userBox.length,
      itemBuilder: (context, index) {
        final key = userBox.keys.elementAt(index);
        final user = userBox.get(key);
        return Card(
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: user['role'] == 'citizen' ? Colors.blue : Colors.orange,
              child: Icon(user['role'] == 'citizen' ? Icons.person : Icons.admin_panel_settings, color: Colors.white),
            ),
            title: Text(key.toString()),
            subtitle: Text("Role: ${user['role']}"),
            trailing: IconButton(
              icon: const Icon(Icons.delete, color: Colors.red),
              onPressed: () {
                userBox.delete(key);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text("User deleted"), backgroundColor: Colors.red),
                );
              },
            ),
          ),
        );
      },
    );
  }
}

class CitizenDashboard extends StatefulWidget {
  const CitizenDashboard({super.key});
  
  @override
  State<CitizenDashboard> createState() => _CitizenDashboardState();
}

class _CitizenDashboardState extends State<CitizenDashboard> {
  String _searchQuery = '';
  String _selectedCategory = 'All';
  
  final List<String> _categories = ['All', 'Roads', 'Health', 'Education', 'Water', 'Energy'];
  
  final Map<String, List<String>> _projectCategories = {
    'Kigali Green City': ['Roads', 'Energy'],
    'Rusizi Hydro-Power': ['Energy', 'Water'],
    'Nyagatare Milk Plant': ['Agriculture'],
    'Bugesera Airport': ['Roads', 'Infrastructure'],
    'Gicumbi Water Supply': ['Water'],
    'Huye Stadium Reno': ['Sports', 'Infrastructure'],
    'Musanze Road Phase 2': ['Roads'],
    'Rubavu Port Dev': ['Infrastructure'],
    'Kigali Financial Sq': ['Infrastructure'],
    'Kayonza Irrigation': ['Water', 'Agriculture'],
  };

  final Map<String, String> _projectImages = {
    'Kigali Green City': 'https://images.pexels.com/photos/466685/pexels-photo-466685.jpeg?w=400',
    'Rusizi Hydro-Power': 'https://images.pexels.com/photos/210607/pexels-photo-210607.jpeg?w=400',
    'Nyagatare Milk Plant': 'https://images.pexels.com/photos/235725/pexels-photo-235725.jpeg?w=400',
    'Bugesera Airport': 'https://images.pexels.com/photos/6267/airport-plane-travel-sunset.jpg?w=400',
    'Gicumbi Water Supply': 'https://images.pexels.com/photos/3998365/pexels-photo-3998365.jpeg?w=400',
    'Huye Stadium Reno': 'https://images.pexels.com/photos/356133/pexels-photo-356133.jpeg?w=400',
    'Musanze Road Phase 2': 'https://images.pexels.com/photos/210182/pexels-photo-210182.jpeg?w=400',
    'Rubavu Port Dev': 'https://images.pexels.com/photos/163016/container-ship-port-boat-163016.jpeg?w=400',
    'Kigali Financial Sq': 'https://images.pexels.com/photos/261892/pexels-photo-261892.jpeg?w=400',
    'Kayonza Irrigation': 'https://images.pexels.com/photos/1869412/pexels-photo-1869412.jpeg?w=400',
  };

  Future<String?> _uploadImage(File imageFile) async {
    try {
      String fileName = 'feedback_${DateTime.now().millisecondsSinceEpoch}.jpg';
      Reference ref = FirebaseStorage.instance.ref().child('citizen_uploads').child(fileName);
      await ref.putFile(imageFile);
      return await ref.getDownloadURL();
    } catch (e) {
      debugPrint("Upload Error: $e");
      return null;
    }
  }

void _showFeedbackDialog(BuildContext context, String projectName) {
  final feedbackController = TextEditingController();
  String? localImageUrl;
  bool isUploading = false;
  int rating = 0;
  bool isSubmitting = false;
  
  showDialog(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) {
      return StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            title: Row(
              children: [
                Icon(Icons.feedback, color: Colors.blue),
                const SizedBox(width: 8),
                Expanded(child: Text(projectName, style: const TextStyle(fontSize: 18))),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.amber.shade50,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      children: [
                        const Text("Rate this project:", style: TextStyle(fontWeight: FontWeight.bold)),
                        const SizedBox(height: 4),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: List.generate(5, (index) {
                            return IconButton(
                              icon: Icon(
                                index < rating ? Icons.star : Icons.star_border,
                                color: Colors.amber,
                                size: 28,
                              ),
                              onPressed: () => setDialogState(() => rating = index + 1),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                            );
                          }),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text("Community Feedback History:", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                  const SizedBox(height: 8),
                  Container(
                    height: 100,
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.grey.shade300),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: StreamBuilder(
                      stream: FirebaseFirestore.instance
                          .collection('citizen_feedback')
                          .where('project', isEqualTo: projectName)
                          .snapshots(),
                      builder: (context, snapshot) {
                        if (!snapshot.hasData) {
                          return const Center(child: CircularProgressIndicator());
                        }
                        if (snapshot.data!.docs.isEmpty) {
                          return const Center(child: Text("No feedback yet", style: TextStyle(fontSize: 12)));
                        }
                        return ListView.builder(
                          padding: const EdgeInsets.all(8),
                          itemCount: snapshot.data!.docs.length > 2 ? 2 : snapshot.data!.docs.length,
                          itemBuilder: (context, index) {
                            var data = snapshot.data!.docs[index].data();
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 4),
                              child: Text(
                                "• ${data['feedback']}",
                                style: const TextStyle(fontSize: 11),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            );
                          },
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (isUploading)
                    const Center(child: CircularProgressIndicator())
                  else if (localImageUrl != null && localImageUrl!.isNotEmpty)
                    Container(
                      height: 100,
                      margin: const EdgeInsets.only(bottom: 8),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        image: DecorationImage(
                          image: NetworkImage(localImageUrl!),
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                  TextField(
                    controller: feedbackController,
                    decoration: const InputDecoration(
                      hintText: "What do you see on site?",
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.edit),
                    ),
                    maxLines: 3,
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: isSubmitting ? null : () => Navigator.pop(dialogContext),
                child: const Text("Cancel"),
              ),
              IconButton(
                icon: const Icon(Icons.add_a_photo),
                onPressed: isUploading || isSubmitting ? null : () async {
                  final picker = ImagePicker();
                  final XFile? image = await picker.pickImage(source: ImageSource.gallery);
                  if (image != null) {
                    setDialogState(() => isUploading = true);
                    File file = File(image.path);
                    String? url = await _uploadImage(file);
                    setDialogState(() {
                      localImageUrl = url;
                      isUploading = false;
                    });
                  }
                },
              ),
              ElevatedButton(
                onPressed: isSubmitting ? null : () async {
                  // Validate
                  if (feedbackController.text.trim().isEmpty) {
                    // Use dialogContext for dialog-specific messages
                    ScaffoldMessenger.of(dialogContext).showSnackBar(
                      const SnackBar(
                        content: Text("Please enter your feedback"),
                        backgroundColor: Colors.orange,
                        duration: Duration(seconds: 2),
                      ),
                    );
                    return;
                  }
                  
                  if (rating == 0) {
                    ScaffoldMessenger.of(dialogContext).showSnackBar(
                      const SnackBar(
                        content: Text("Please rate this project"),
                        backgroundColor: Colors.orange,
                        duration: Duration(seconds: 2),
                      ),
                    );
                    return;
                  }
                  
                  setDialogState(() => isSubmitting = true);
                  
                  try {
                    // Save to Firebase
                    await FirebaseFirestore.instance.collection('citizen_feedback').add({
                      'project': projectName,
                      'feedback': feedbackController.text.trim(),
                      'imageUrl': localImageUrl,
                      'rating': rating,
                      'date': DateTime.now(),
                      'reply': null,
                      'userId': AuthService.getCurrentUserId(),
                    });
                    
                    // Close dialog FIRST
                    if (dialogContext.mounted) {
                      Navigator.pop(dialogContext);
                    }
                    
                    // Use the original page context for the success message
                    // This context is still valid because it's from the page, not the dialog
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Row(
                            children: [
                              Icon(Icons.check_circle, color: Colors.white),
                              SizedBox(width: 8),
                              Text("Feedback submitted successfully!"),
                            ],
                          ),
                          backgroundColor: Colors.green,
                          duration: Duration(seconds: 2),
                        ),
                      );
                      
                      // Refresh the page to show updated feedback count
                      setState(() {});
                    }
                  } catch (e) {
                    if (dialogContext.mounted) {
                      setDialogState(() => isSubmitting = false);
                      ScaffoldMessenger.of(dialogContext).showSnackBar(
                        SnackBar(
                          content: Text("Error: ${e.toString()}"),
                          backgroundColor: Colors.red,
                        ),
                      );
                    }
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.green,
                  foregroundColor: Colors.white,
                ),
                child: isSubmitting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text("Submit"),
              ),
            ],
          );
        },
      );
    },
  );
}
  void _logout(BuildContext context) {
    AuthService.logout();
    Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => const RoleSelectorPage()));
  }

  void _showUserFeedback(BuildContext context) {
    Navigator.push(context, MaterialPageRoute(builder: (context) => const UserFeedbackHistoryPage()));
  }

  @override
  Widget build(BuildContext context) {
    final projectBox = Hive.box('projectBox');
    
    return Scaffold(
      appBar: AppBar(
        title: const Text("RDS Citizen Portal"),
        backgroundColor: Colors.blue,
        actions: [
          IconButton(icon: const Icon(Icons.feedback), onPressed: () => _showUserFeedback(context), tooltip: 'My Feedback'),
          IconButton(icon: const Icon(Icons.logout), onPressed: () => _logout(context), tooltip: 'Logout'),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(100),
          child: Padding(
            padding: const EdgeInsets.all(8.0),
            child: Column(
              children: [
                TextField(
                  onChanged: (value) => setState(() => _searchQuery = value.toLowerCase()),
                  decoration: const InputDecoration(
                    hintText: "Search projects...",
                    prefixIcon: Icon(Icons.search),
                    border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(30))),
                    filled: true,
                    fillColor: Colors.white,
                  ),
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: _categories.map((cat) => Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: FilterChip(
                        label: Text(cat),
                        selected: _selectedCategory == cat,
                        onSelected: (selected) => setState(() => _selectedCategory = selected ? cat : 'All'),
                        backgroundColor: Colors.white,
                        selectedColor: Colors.blue.shade100,
                      ),
                    )).toList(),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      body: ValueListenableBuilder(
        valueListenable: projectBox.listenable(),
        builder: (context, box, _) {
          if (box.isEmpty) {
            return const Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(Icons.build, size: 64, color: Colors.grey),
              SizedBox(height: 16),
              Text("No projects available"),
            ]));
          }
          
          List<dynamic> filteredProjects = box.values.where((project) {
            bool matchesSearch = _searchQuery.isEmpty || 
                project['title'].toLowerCase().contains(_searchQuery) ||
                project['location'].toLowerCase().contains(_searchQuery);
            bool matchesCategory = _selectedCategory == 'All' ||
                (_projectCategories[project['title']]?.contains(_selectedCategory) ?? false);
            return matchesSearch && matchesCategory;
          }).toList();
          
          return StreamBuilder(
            stream: FirebaseFirestore.instance.collection('citizen_feedback')
                .where('userId', isEqualTo: AuthService.getCurrentUserId()).snapshots(),
            builder: (context, feedbackSnapshot) {
              int totalFeedback = feedbackSnapshot.hasData ? feedbackSnapshot.data!.docs.length : 0;
              
              return Column(
                children: [
                  Container(
                    margin: const EdgeInsets.all(12),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(colors: [Colors.blue, Colors.green]),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        Column(children: [
                          const Icon(Icons.feedback, color: Colors.white, size: 32),
                          const SizedBox(height: 4),
                          Text("$totalFeedback", style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.white)),
                          const Text("Total Feedback", style: TextStyle(color: Colors.white70, fontSize: 12)),
                        ]),
                        Column(children: [
                          const Icon(Icons.build, color: Colors.white, size: 32),
                          const SizedBox(height: 4),
                          Text("${filteredProjects.length}", style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.white)),
                          const Text("Active Projects", style: TextStyle(color: Colors.white70, fontSize: 12)),
                        ]),
                        Column(children: [
                          const Icon(Icons.check_circle, color: Colors.white, size: 32),
                          const SizedBox(height: 4),
                          Text("${filteredProjects.where((p) => (p['progress'] ?? 0) > 0.8).length}", style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.white)),
                          const Text("Near Complete", style: TextStyle(color: Colors.white70, fontSize: 12)),
                        ]),
                      ],
                    ),
                  ),
                  Expanded(
                    child: GridView.builder(
                      padding: const EdgeInsets.all(12),
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        childAspectRatio: 0.75,
                        mainAxisSpacing: 12,
                        crossAxisSpacing: 12,
                      ),
                      itemCount: filteredProjects.length,
                      itemBuilder: (context, index) {
                        final project = filteredProjects[index];
                        final projectTitle = project['title'];
                        final imageUrl = _projectImages[projectTitle] ?? 'https://picsum.photos/id/100/300/200';
                        
                        return InkWell(
                          onTap: () => _showFeedbackDialog(context, projectTitle),
                          child: Card(
                            clipBehavior: Clip.antiAlias,
                            elevation: 4,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Expanded(
                                  flex: 2,
                                  child: Image.network(
                                    imageUrl,
                                    fit: BoxFit.cover,
                                    width: double.infinity,
                                    loadingBuilder: (context, child, progress) {
                                      if (progress == null) return child;
                                      return Container(
                                        color: Colors.blue.shade100,
                                        child: const Center(child: CircularProgressIndicator()),
                                      );
                                    },
                                    errorBuilder: (context, error, stackTrace) => Container(
                                      color: Colors.blue.shade100,
                                      child: Column(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          const Icon(Icons.image_not_supported, size: 40, color: Colors.blue),
                                          Text(projectTitle, style: const TextStyle(fontSize: 10)),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                Expanded(
                                  flex: 1,
                                  child: Padding(
                                    padding: const EdgeInsets.all(10),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Text(projectTitle, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12), maxLines: 1),
                                        const SizedBox(height: 4),
                                        Text(project['location'] ?? 'Rwanda', style: TextStyle(fontSize: 10, color: Colors.grey.shade600)),
                                        const SizedBox(height: 6),
                                        LinearProgressIndicator(
                                          value: project['progress'] ?? 0.1,
                                          backgroundColor: Colors.grey.shade200,
                                          color: Colors.green,
                                          minHeight: 4,
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          '${((project['progress'] ?? 0.1) * 100).toInt()}%',
                                          style: TextStyle(fontSize: 9, color: Colors.grey.shade600),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}
class UserFeedbackHistoryPage extends StatelessWidget {
  const UserFeedbackHistoryPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("My Feedback"), backgroundColor: Colors.blue),
      body: StreamBuilder(
        stream: FirebaseFirestore.instance.collection('citizen_feedback')
            .where('userId', isEqualTo: AuthService.getCurrentUserId())
            .orderBy('date', descending: true)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
          if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
            return const Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(Icons.feedback_outlined, size: 64, color: Colors.grey),
              SizedBox(height: 16),
              Text("No feedback submitted yet"),
            ]));
          }
          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: snapshot.data!.docs.length,
            itemBuilder: (context, index) {
              var data = snapshot.data!.docs[index].data();
              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(data['project'], style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.blue)),
                      const SizedBox(height: 4),
                      Text(data['feedback'], style: const TextStyle(fontSize: 14)),
                      if (data['rating'] != null) ...[
                        const SizedBox(height: 4),
                        Row(children: List.generate(5, (i) => Icon(i < data['rating'] ? Icons.star : Icons.star_border, size: 14, color: Colors.amber))),
                      ],
                      if (data['imageUrl'] != null && data['imageUrl'].toString().isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Image.network(data['imageUrl'], height: 100, fit: BoxFit.cover),
                      ],
                      const SizedBox(height: 8),
                      Text("Date: ${(data['date'] as Timestamp).toDate().toString().split(' ')[0]}", style: const TextStyle(fontSize: 10, color: Colors.grey)),
                      if (data['reply'] != null && data['reply'].toString().isNotEmpty) ...[
                        const Divider(),
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(color: Colors.green.shade50, borderRadius: BorderRadius.circular(8)),
                          child: Row(children: [
                            const Icon(Icons.reply, size: 16, color: Colors.green),
                            const SizedBox(width: 8),
                            Expanded(child: Text(data['reply'].toString(), style: const TextStyle(fontSize: 12))),
                          ]),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

void _seedProjects(Box box) {
  List<Map<String, dynamic>> initialProjects = [
    {'title': 'Kigali Green City', 'location': 'Kinyinya', 'progress': 0.35, 'imageUrl': ''},
    {'title': 'Rusizi Hydro-Power', 'location': 'Rusizi', 'progress': 0.80, 'imageUrl': ''},
    {'title': 'Nyagatare Milk Plant', 'location': 'Nyagatare', 'progress': 0.60, 'imageUrl': ''},
    {'title': 'Bugesera Airport', 'location': 'Bugesera', 'progress': 0.45, 'imageUrl': ''},
    {'title': 'Gicumbi Water Supply', 'location': 'Gicumbi', 'progress': 0.90, 'imageUrl': ''},
    {'title': 'Huye Stadium Reno', 'location': 'Huye', 'progress': 0.75, 'imageUrl': ''},
    {'title': 'Musanze Road Phase 2', 'location': 'Musanze', 'progress': 0.20, 'imageUrl': ''},
    {'title': 'Rubavu Port Dev', 'location': 'Rubavu', 'progress': 0.15, 'imageUrl': ''},
    {'title': 'Kigali Financial Sq', 'location': 'Nyarugenge', 'progress': 0.50, 'imageUrl': ''},
    {'title': 'Kayonza Irrigation', 'location': 'Kayonza', 'progress': 0.40, 'imageUrl': ''},
  ];
  for (var project in initialProjects) { box.add(project); }
}