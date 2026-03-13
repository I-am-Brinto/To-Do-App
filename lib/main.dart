import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:timezone/data/latest.dart' as tzdata;
import 'dart:io' show Platform;
import 'package:shared_preferences/shared_preferences.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  tzdata.initializeTimeZones();
  runApp(const TodoApp());
}

class TodoApp extends StatefulWidget {
  const TodoApp({super.key});

  @override
  State<TodoApp> createState() => _TodoAppState();
}

class _TodoAppState extends State<TodoApp> {
  bool _isDarkMode = false;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Todo App with Notifications',
      theme: ThemeData(
        brightness: _isDarkMode ? Brightness.dark : Brightness.light,
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
        useMaterial3: true,
        appBarTheme: AppBarTheme(
          backgroundColor: _isDarkMode ? Colors.black87 : Colors.deepPurple,
          foregroundColor: Colors.white,
        ),
      ),
      home: SplashScreen(
        onThemeChanged: (isDark) {
          setState(() {
            _isDarkMode = isDark;
          });
        },
      ),
      debugShowCheckedModeBanner: false,
    );
  }
}

class SplashScreen extends StatefulWidget {
  final Function(bool) onThemeChanged;
  const SplashScreen({super.key, required this.onThemeChanged});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  bool _isDarkMode = false;

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(seconds: 2), () {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (context) => TodoHomePage(
            isDarkMode: _isDarkMode,
            onThemeChanged: widget.onThemeChanged,
          ),
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _isDarkMode ? Colors.black87 : Colors.deepPurple[50],
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: _isDarkMode ? [Colors.black87, Colors.blueGrey[900]!] : [Colors.deepPurple[50]!, Colors.white],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: _isDarkMode ? Colors.white : Colors.deepPurple,
                  borderRadius: BorderRadius.circular(15),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black26,
                      blurRadius: 10,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                child: Text(
                  'TO DO',
                  style: TextStyle(
                    fontSize: 48,
                    fontWeight: FontWeight.bold,
                    color: _isDarkMode ? Colors.black87 : Colors.white,
                    letterSpacing: 4,
                  ),
                ),
              ),
              const SizedBox(height: 30),
              const Text('Your Personal Task Manager', style: TextStyle(fontSize: 18, color: Colors.grey)),
              const SizedBox(height: 40),
              const CircularProgressIndicator(color: Colors.deepPurple),
              const SizedBox(height: 20),
              const Text('Loading...', style: TextStyle(fontSize: 16, color: Colors.grey)),
            ],
          ),
        ),
      ),
    );
  }
}

class Todo {
  final String id;
  final String title;
  final String description;
  final DateTime dueDate;
  final bool isCompleted;
  final TaskPriority priority;

  Todo({required this.id, required this.title, required this.description, required this.dueDate, this.isCompleted = false, this.priority = TaskPriority.medium});

  Todo copyWith({String? id, String? title, String? description, DateTime? dueDate, bool? isCompleted, TaskPriority? priority}) {
    return Todo(
      id: id ?? this.id,
      title: title ?? this.title,
      description: description ?? this.description,
      dueDate: dueDate ?? this.dueDate,
      isCompleted: isCompleted ?? this.isCompleted,
      priority: priority ?? this.priority,
    );
  }

  String toStorageString() => '$id|$title|$description|${dueDate.toIso8601String()}|$isCompleted|${priority.name}';

  static Todo fromStorageString(String s) {
    final parts = s.split('|');
    if (parts.length >= 6) {
      return Todo(
        id: parts[0],
        title: parts[1],
        description: parts[2],
        dueDate: DateTime.parse(parts[3]),
        isCompleted: parts[4] == 'true',
        priority: TaskPriority.values.firstWhere((p) => p.name == parts[5], orElse: () => TaskPriority.medium),
      );
    }
    return Todo(id: DateTime.now().millisecondsSinceEpoch.toString(), title: 'Task', description: 'Description', dueDate: DateTime.now());
  }
}

enum TaskPriority { low, medium, high }

class TodoHomePage extends StatefulWidget {
  final bool isDarkMode;
  final Function(bool) onThemeChanged;
  const TodoHomePage({super.key, this.isDarkMode = false, required this.onThemeChanged});

  @override
  State<TodoHomePage> createState() => _TodoHomePageState();
}

class _TodoHomePageState extends State<TodoHomePage> {
  final List<Todo> _todos = [];
  final FlutterLocalNotificationsPlugin _notificationsPlugin = FlutterLocalNotificationsPlugin();
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _descriptionController = TextEditingController();
  DateTime _selectedDate = DateTime.now();
  TimeOfDay _selectedTime = TimeOfDay.now();
  TaskPriority _selectedPriority = TaskPriority.medium;
  bool _isDarkMode = false;

  @override
  void initState() {
    super.initState();
    _isDarkMode = widget.isDarkMode;
    _initNotifications();
    _loadTodos();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _initNotifications() async {
    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    const iOS = DarwinInitializationSettings(requestAlertPermission: true, requestBadgePermission: true, requestSoundPermission: true);
    const settings = InitializationSettings(android: android, iOS: iOS);
    await _notificationsPlugin.initialize(settings);
    await _requestNotificationPermissions();
  }

  Future<void> _requestNotificationPermissions() async {
    try {
      if (Platform.isIOS) {
        await _notificationsPlugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()?.requestPermissions(alert: true, badge: true, sound: true);
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Notification permissions requested!'), duration: Duration(seconds: 2)));
      }
    } catch (e) {
      // ignore
    }
  }

  Future<void> _loadTodos() async {
    final prefs = await SharedPreferences.getInstance();
    final todoData = prefs.getStringList('todos');
    if (todoData != null && todoData.isNotEmpty) {
      setState(() {
        _todos.clear();
        for (final s in todoData) {
          _todos.add(Todo.fromStorageString(s));
        }
      });
    }
  }

  Future<void> _saveTodos() async {
    final prefs = await SharedPreferences.getInstance();
    final data = _todos.map((t) => t.toStorageString()).toList();
    await prefs.setStringList('todos', data);
  }

  Future<void> _showAddTodoDialog() async {
    _titleController.clear();
    _descriptionController.clear();
    _selectedDate = DateTime.now();
    _selectedTime = TimeOfDay.now();
    _selectedPriority = TaskPriority.medium;

    await showDialog(
      context: context,
      builder: (BuildContext context) {
        return StatefulBuilder(builder: (context, dialogSetState) {
          return AlertDialog(
            title: const Text('Add New Todo'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(controller: _titleController, decoration: const InputDecoration(labelText: 'Title', border: OutlineInputBorder())),
                  const SizedBox(height: 10),
                  TextField(controller: _descriptionController, maxLines: 3, decoration: const InputDecoration(labelText: 'Description', border: OutlineInputBorder())),
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(child: ListTile(title: Text(_selectedDate.toLocal().toString().split(' ')[0]), trailing: const Icon(Icons.calendar_today), onTap: () async {
                      final DateTime? picked = await showDatePicker(context: context, initialDate: _selectedDate, firstDate: DateTime(2023), lastDate: DateTime(2030));
                      if (picked != null) dialogSetState(() => _selectedDate = picked);
                    })),
                    Expanded(child: ListTile(title: Text(_selectedTime.format(context)), trailing: const Icon(Icons.access_time), onTap: () async {
                      final TimeOfDay? picked = await showTimePicker(context: context, initialTime: _selectedTime);
                      if (picked != null) dialogSetState(() => _selectedTime = picked);
                    })),
                  ]),
                  const SizedBox(height: 10),
                  const Text('Priority:'),
                  Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: TaskPriority.values.map((priority) {
                    return Row(children: [
                      Radio<TaskPriority>(value: priority, groupValue: _selectedPriority, onChanged: (TaskPriority? v) => dialogSetState(() => _selectedPriority = v!)),
                      Text(priority.name.toUpperCase()),
                    ]);
                  }).toList()),
                ],
              ),
            ),
            actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')), ElevatedButton(onPressed: _addTodo, child: const Text('Add Todo'))],
          );
        });
      },
    );
  }

  Future<void> _addTodo() async {
    if (_titleController.text.isEmpty) return;
    final due = DateTime(_selectedDate.year, _selectedDate.month, _selectedDate.day, _selectedTime.hour, _selectedTime.minute);
    final newTodo = Todo(id: DateTime.now().millisecondsSinceEpoch.toString(), title: _titleController.text, description: _descriptionController.text, dueDate: due, priority: _selectedPriority);
    setState(() => _todos.add(newTodo));
    await _saveTodos();
    _scheduleNotification(newTodo);
    if (mounted) Navigator.pop(context);
  }

  void _scheduleNotification(Todo todo) async {
    final scheduledDate = tz.TZDateTime.from(todo.dueDate, tz.local);
    try {
      final androidDetails = AndroidNotificationDetails(
        'todo_channel',
        'Todo Reminders',
        importance: Importance.high,
        priority: Priority.high,
        playSound: true,
      );

      final iosDetails = DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      );

      final details = NotificationDetails(android: androidDetails, iOS: iosDetails);

      await _notificationsPlugin.zonedSchedule(
        int.parse(todo.id),
        'Task Remaining!',
        '${todo.title} is still pending. You still need to complete this task.',
        scheduledDate,
        details,
        androidAllowWhileIdle: true,
        uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
      );
    } catch (e) {
      // ignore scheduling errors
    }
  }

  Future<void> _toggleTodo(int index) async {
    final bool newCompleted = !_todos[index].isCompleted;
    setState(() => _todos[index] = _todos[index].copyWith(isCompleted: newCompleted));

    // If task is now completed, cancel its scheduled notification.
    // If it's marked incomplete again, reschedule the reminder.
    try {
      if (newCompleted) {
        await _notificationsPlugin.cancel(int.parse(_todos[index].id));
      } else {
        // reschedule for the task's dueDate
        _scheduleNotification(_todos[index]);
      }
    } catch (_) {}

    await _saveTodos();
  }

  Future<void> _deleteTodo(int index) async {
    final removed = _todos[index];
    setState(() => _todos.removeAt(index));
    try {
      await _notificationsPlugin.cancel(int.parse(removed.id));
    } catch (_) {}
    await _saveTodos();
  }

  Color _getPriorityColor(TaskPriority p) {
    switch (p) {
      case TaskPriority.high:
        return Colors.red;
      case TaskPriority.medium:
        return Colors.orange;
      case TaskPriority.low:
        return Colors.green;
    }
  }

  Color _getCardColor(TaskPriority priority, bool isDark) {
    if (isDark) {
      switch (priority) {
        case TaskPriority.high:
          return Colors.red[900]!;
        case TaskPriority.medium:
          return Colors.orange[900]!;
        case TaskPriority.low:
          return Colors.green[900]!;
      }
    }
    switch (priority) {
      case TaskPriority.high:
        return Colors.red[50]!;
      case TaskPriority.medium:
        return Colors.orange[50]!;
      case TaskPriority.low:
        return Colors.green[50]!;
    }
  }

  Color _getTextColor(bool isDark) => isDark ? Colors.white : Colors.black87;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Todo App'), actions: [IconButton(icon: Icon(_isDarkMode ? Icons.wb_sunny : Icons.nightlight), onPressed: () => setState(() => _isDarkMode = !_isDarkMode))]),
      body: Container(
        decoration: BoxDecoration(gradient: LinearGradient(colors: _isDarkMode ? [Colors.black87, Colors.blueGrey[900]!] : [Colors.deepPurple[50]!, Colors.white], begin: Alignment.topCenter, end: Alignment.bottomCenter)),
        child: _todos.isEmpty
            ? Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [const Icon(Icons.task_alt, size: 80, color: Colors.deepPurple), const SizedBox(height: 20), const Text('No todos yet!', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)), const SizedBox(height: 10), const Text('Tap the + button to add your first todo')]))
            : ListView.builder(padding: const EdgeInsets.all(16), itemCount: _todos.length, itemBuilder: (context, index) {
                final todo = _todos[index];
                return Card(elevation: 4, margin: const EdgeInsets.only(bottom: 12), color: _getCardColor(todo.priority, _isDarkMode), child: ListTile(leading: CircleAvatar(backgroundColor: _getPriorityColor(todo.priority), child: Text(todo.priority == TaskPriority.high ? '🔥' : todo.priority == TaskPriority.medium ? '⚠️' : '✓', style: const TextStyle(fontSize: 16))), title: Text(todo.title, style: TextStyle(decoration: todo.isCompleted ? TextDecoration.lineThrough : null, color: todo.isCompleted ? Colors.grey : _getTextColor(_isDarkMode))), subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(todo.description, style: TextStyle(color: _getTextColor(_isDarkMode))), const SizedBox(height: 4), Row(children: [Icon(Icons.calendar_today, size: 16, color: _getTextColor(_isDarkMode)), const SizedBox(width: 4), Text(todo.dueDate.toLocal().toString().split('.')[0], style: TextStyle(fontSize: 12, color: _getTextColor(_isDarkMode)))])]), trailing: Row(mainAxisSize: MainAxisSize.min, children: [Checkbox(value: todo.isCompleted, onChanged: (_) => _toggleTodo(index)), IconButton(icon: const Icon(Icons.delete, color: Colors.red), onPressed: () => _deleteTodo(index))]), onTap: () => _showTodoDetails(todo)));
              }),
      ),
      floatingActionButton: FloatingActionButton(onPressed: _showAddTodoDialog, tooltip: 'Add Todo', child: const Icon(Icons.add)),
    );
  }

  void _showTodoDetails(Todo todo) {
    showDialog(context: context, builder: (BuildContext context) {
      return AlertDialog(title: Text(todo.title), content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Description: ${todo.description}'), const SizedBox(height: 10), Text('Due: ${todo.dueDate.toLocal().toString()}'), const SizedBox(height: 10), Text('Priority: ${todo.priority.name.toUpperCase()}', style: TextStyle(color: _getPriorityColor(todo.priority), fontWeight: FontWeight.bold))]), actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))]);
    });
  }

}
