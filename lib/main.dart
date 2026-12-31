import 'package:material_ui/material_ui.dart';

import 'data/repositories/chat_repository.dart';
import 'data/services/rigpilot_api.dart';
import 'data/services/settings_store.dart';
import 'ui/core/theme.dart';
import 'ui/features/chat/view_models/chat_view_model.dart';
import 'ui/features/chat/views/chat_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final repository = ChatRepository(
    api: RigPilotApi(),
    store: SettingsStore(),
  );
  final viewModel = ChatViewModel(
    repository: repository,
    autoCheckUpdates: true,
  )..init();
  runApp(RigPilotApp(viewModel: viewModel));
}

class RigPilotApp extends StatelessWidget {
  const RigPilotApp({super.key, required this.viewModel});

  final ChatViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Local Agent',
      debugShowCheckedModeBanner: false,
      theme: buildRigPilotTheme(),
      home: ChatScreen(viewModel: viewModel),
    );
  }
}
