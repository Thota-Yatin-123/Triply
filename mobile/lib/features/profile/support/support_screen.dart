import 'package:material_ui/material_ui.dart';

import '../../../core/common/triply_feedback.dart';
import '../../../core/theme/triply_tokens.dart';
import '../widgets/profile_common.dart';
import 'support_api.dart';

class SupportScreen extends StatefulWidget {
  const SupportScreen({super.key});

  @override
  State<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends State<SupportScreen> {
  List<Map<String, dynamic>> _tickets = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadTickets();
  }

  Future<void> _loadTickets() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final tickets = await SupportApi.listTickets();
      if (!mounted) return;
      setState(() {
        _tickets = tickets;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _createTicket() async {
    final created = await Navigator.of(context)
        .push<bool>(profileRoute<bool>(const CreateSupportTicketScreen()));

    if (created == true && mounted) {
      await _loadTickets();
    }
  }

  void _openTicket(Map<String, dynamic> ticket) async {
    await Navigator.of(context).push(
      profileRoute<void>(
        SupportTicketDetailScreen(ticketId: ticket['id'].toString()),
      ),
    );

    if (mounted) _loadTickets();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Support')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _createTicket,
        icon: const Icon(Icons.add),
        label: const Text('New ticket'),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _loadTickets,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(
              TriplySpacing.pageGutter,
              TriplySpacing.sm,
              TriplySpacing.pageGutter,
              96,
            ),
            children: [
              if (_loading)
                const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_error != null)
                _MessageState(
                  icon: Icons.cloud_off_outlined,
                  title: 'Could not load tickets',
                  message: _error,
                  action: TextButton(
                    onPressed: _loadTickets,
                    child: const Text('Try again'),
                  ),
                )
              else if (_tickets.isEmpty)
                const _MessageState(
                  icon: Icons.inbox_outlined,
                  title: 'No tickets yet',
                )
              else
                for (final ticket in _tickets)
                  Padding(
                    padding: const EdgeInsets.only(bottom: TriplySpacing.sm),
                    child: _TicketCard(
                      ticket: ticket,
                      onTap: () => _openTicket(ticket),
                    ),
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TicketCard extends StatelessWidget {
  const _TicketCard({required this.ticket, required this.onTap});

  final Map<String, dynamic> ticket;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final reference = ticket['reference']?.toString() ?? '';
    final subject = ticket['subject']?.toString() ?? 'Support request';
    final status = ticket['status']?.toString() ?? 'open';
    final created = _formatDate(ticket['created_at']);

    return ProfileCard(
      padding: EdgeInsets.zero,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(TriplySpacing.md),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(subject, style: TriplyType.title),
                    Text('$reference  ·  $created', style: TriplyType.caption),
                    const SizedBox(height: TriplySpacing.xs),
                    _StatusLabel(status: status),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded),
            ],
          ),
        ),
      ),
    );
  }
}

class CreateSupportTicketScreen extends StatefulWidget {
  const CreateSupportTicketScreen({super.key});

  @override
  State<CreateSupportTicketScreen> createState() =>
      _CreateSupportTicketScreenState();
}

class _CreateSupportTicketScreenState extends State<CreateSupportTicketScreen> {
  final _formKey = GlobalKey<FormState>();
  final _subject = TextEditingController();
  final _description = TextEditingController();

  String _category = 'technical';
  bool _submitting = false;

  @override
  void dispose() {
    _subject.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    final feedback = context.feedback;
    setState(() => _submitting = true);

    try {
      await SupportApi.createTicket(
        subject: _subject.text.trim(),
        category: _category,
        description: _description.text.trim(),
      );
      feedback.success('Ticket submitted.');
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      feedback.error(e.toString());
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('New ticket')),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(TriplySpacing.pageGutter),
            children: [
              TextFormField(
                controller: _subject,
                maxLength: 120,
                decoration: const InputDecoration(labelText: 'Subject'),
                validator: (value) {
                  if (value == null || value.trim().length < 3) {
                    return 'Enter at least 3 characters.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: _category,
                decoration: const InputDecoration(labelText: 'Category'),
                items: const [
                  DropdownMenuItem(value: 'account', child: Text('Account')),
                  DropdownMenuItem(
                    value: 'booking',
                    child: Text('Bookings and trips'),
                  ),
                  DropdownMenuItem(value: 'payments', child: Text('Payments')),
                  DropdownMenuItem(
                    value: 'technical',
                    child: Text('Technical issue'),
                  ),
                  DropdownMenuItem(value: 'other', child: Text('Other')),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _category = value);
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _description,
                minLines: 5,
                maxLines: 8,
                maxLength: 5000,
                decoration: const InputDecoration(
                  labelText: 'Description',
                  alignLabelWithHint: true,
                ),
                validator: (value) {
                  if (value == null || value.trim().length < 10) {
                    return 'Please enter at least 10 characters.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _submitting ? null : _submit,
                child: _submitting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Submit ticket'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class SupportTicketDetailScreen extends StatefulWidget {
  const SupportTicketDetailScreen({super.key, required this.ticketId});

  final String ticketId;

  @override
  State<SupportTicketDetailScreen> createState() =>
      _SupportTicketDetailScreenState();
}

class _SupportTicketDetailScreenState extends State<SupportTicketDetailScreen> {
  final _message = TextEditingController();
  final _scrollController = ScrollController();

  Map<String, dynamic>? _ticket;
  List<Map<String, dynamic>> _messages = [];
  bool _loading = true;
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _message.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    setState(() {
      _loading = !silent;
      _error = null;
    });

    try {
      final result = await SupportApi.getTicket(widget.ticketId);
      if (!mounted) return;

      final ticket = result['ticket'];
      final messages = result['messages'];

      setState(() {
        _ticket = ticket is Map ? Map<String, dynamic>.from(ticket) : null;
        _messages = messages is List
            ? messages
                  .whereType<Map>()
                  .map((item) => Map<String, dynamic>.from(item))
                  .toList()
            : [];
        _loading = false;
      });

      if (silent) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!_scrollController.hasClients) return;
          _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _send() async {
    final text = _message.text.trim();
    if (text.isEmpty || _sending) return;

    final feedback = context.feedback;
    setState(() => _sending = true);

    try {
      await SupportApi.sendMessage(ticketId: widget.ticketId, message: text);
      if (!mounted) return;
      _message.clear();
      await _load(silent: true);
    } catch (e) {
      feedback.error(e.toString());
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Widget _summary(Map<String, dynamic> ticket) {
    return ProfileCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(ticket['subject']?.toString() ?? '', style: TriplyType.title),
          Text(
            '${ticket['reference'] ?? ''}  ·  ${_formatDate(ticket['created_at'])}',
            style: TriplyType.caption,
          ),
          const SizedBox(height: TriplySpacing.xs),
          _StatusLabel(status: ticket['status']?.toString() ?? 'open'),
          const SizedBox(height: TriplySpacing.sm),
          Text(ticket['description']?.toString() ?? '', style: TriplyType.body),
        ],
      ),
    );
  }

  Widget _bubble(Map<String, dynamic> message) {
    final isUser = message['sender_type'] == 'user';
    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.78,
        ),
        margin: const EdgeInsets.only(bottom: TriplySpacing.sm),
        padding: const EdgeInsets.all(TriplySpacing.sm),
        decoration: BoxDecoration(
          color: isUser ? TriplyColors.skyTint : TriplyColors.surface,
          borderRadius: TriplyRadii.controlRadius,
          border: Border.all(color: TriplyColors.divider),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(isUser ? 'You' : 'Triply Support', style: TriplyType.caption),
            Text(message['message']?.toString() ?? '', style: TriplyType.body),
            Text(_formatDate(message['created_at']), style: TriplyType.caption),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ticket = _ticket;
    final closed = ticket?['status'] == 'closed';

    return Scaffold(
      appBar: AppBar(title: const Text('Ticket details')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? _MessageState(
              icon: Icons.error_outline,
              title: 'Unable to load ticket',
              message: _error,
              action: TextButton(
                onPressed: _load,
                child: const Text('Try again'),
              ),
            )
          : ticket == null
          ? const Center(child: Text('Ticket not found.'))
          : Column(
              children: [
                Expanded(
                  child: ListView(
                    controller: _scrollController,
                    padding: const EdgeInsets.all(TriplySpacing.md),
                    children: [
                      _summary(ticket),
                      const SizedBox(height: TriplySpacing.md),
                      if (_messages.isEmpty)
                        Text(
                          'No replies yet',
                          style: TriplyType.caption,
                          textAlign: TextAlign.center,
                        ),
                      for (final message in _messages) _bubble(message),
                    ],
                  ),
                ),
                if (closed)
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('This ticket is closed.'),
                  )
                else
                  SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _message,
                              minLines: 1,
                              maxLines: 4,
                              decoration: const InputDecoration(
                                hintText: 'Write a reply...',
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton(
                            style: IconButton.styleFrom(
                              backgroundColor: TriplyColors.skyTint,
                              foregroundColor: TriplyColors.inkMuted,
                              disabledBackgroundColor: TriplyColors.skyTint,
                              disabledForegroundColor: TriplyColors.inkMuted,
                            ),
                            onPressed: _sending ? null : _send,
                            tooltip: 'Send reply',
                            icon: _sending
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.send_rounded),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}

class _StatusLabel extends StatelessWidget {
  const _StatusLabel({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final label = switch (status) {
      'in_progress' => 'In progress',
      'waiting_for_user' => 'Waiting for you',
      'resolved' => 'Resolved',
      'closed' => 'Closed',
      _ => 'Open',
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: TriplyColors.skyTint,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(label, style: TriplyType.caption),
    );
  }
}

class _MessageState extends StatelessWidget {
  const _MessageState({
    required this.icon,
    required this.title,
    this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 20),
      child: Column(
        children: [
          Icon(icon, size: 42, color: TriplyColors.skyDeep),
          const SizedBox(height: TriplySpacing.sm),
          Text(title, style: TriplyType.title, textAlign: TextAlign.center),
          if (message != null)
            Text(
              message!,
              style: TriplyType.caption,
              textAlign: TextAlign.center,
            ),
          ?action,
        ],
      ),
    );
  }
}

String _formatDate(dynamic value) {
  if (value == null) return '';
  final date = DateTime.tryParse(value.toString())?.toLocal();
  if (date == null) return '';

  final day = date.day.toString().padLeft(2, '0');
  final month = date.month.toString().padLeft(2, '0');
  return '$day/$month/${date.year}';
}
