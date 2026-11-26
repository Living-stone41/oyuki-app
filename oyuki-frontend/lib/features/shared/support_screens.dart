import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../auth/auth_controller.dart';

/// Where this role's support screens live, e.g. "/customer/support".
String supportPath(WidgetRef ref) => '${ref.read(authProvider).user?.homePath ?? ''}/support';

class TicketStatusPill extends StatelessWidget {
  const TicketStatusPill(this.status, {super.key});
  final String status;

  @override
  Widget build(BuildContext context) {
    final (label, color, background) = switch (status) {
      'ANSWERED' => ('Oyuki replied', AppColors.green, AppColors.greenSoft),
      'CLOSED' => ('Closed', AppColors.muted, AppColors.field),
      _ => ('Waiting for Oyuki', AppColors.amber, AppColors.amberSoft),
    };
    return Pill(label, color: color, background: background);
  }
}

// -------------------------------------------------------------- ticket list

class SupportListScreen extends ConsumerWidget {
  const SupportListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tickets = ref.watch(myTicketsProvider);
    final base = supportPath(ref);
    return Scaffold(
      appBar: AppBar(title: const Text('Support')),
      body: asyncView(
        tickets,
        onRetry: () => ref.invalidate(myTicketsProvider),
        data: (items) => items.isEmpty
            ? EmptyState(
                icon: Icons.headset_mic_outlined,
                title: 'How can we help?',
                message: 'Ask a question or report a problem. The Oyuki team replies here, '
                    'and you get a notification.',
                actionLabel: 'Contact support',
                onAction: () => context.push('$base/new'),
                below: const Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: _AssistantCard(),
                ),
              )
            : RefreshIndicator(
                onRefresh: () => ref.refresh(myTicketsProvider.future),
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                  itemCount: items.length + 1,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    if (index == 0) return const _AssistantCard();
                    final t = items[index - 1];
                    return AppCard(
                      onTap: () => context.push('$base/${t.id}'),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(t.subject,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                              ),
                              const SizedBox(width: 8),
                              TicketStatusPill(t.status),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            t.lastMessage,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: AppColors.muted, fontSize: 13),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '#${t.id} · ${ticketCategoryLabel(t.category)} · ${timeAgo(t.lastMessageAt ?? t.createdAt)}',
                            style: const TextStyle(color: AppColors.faint, fontSize: 12),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
      ),
      floatingActionButton: (tickets.asData?.value.isEmpty ?? true)
          ? null
          : FloatingActionButton.extended(
              onPressed: () => context.push('$base/new'),
              backgroundColor: AppColors.green,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add_rounded),
              label: const Text('New ticket'),
            ),
    );
  }
}

// --------------------------------------------------------------- new ticket

Future<XFile?> pickSupportPhoto(BuildContext context) async {
  final source = await showModalBottomSheet<ImageSource>(
    context: context,
    builder: (sheetContext) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: const Text('Take a photo'),
            onTap: () => Navigator.of(sheetContext).pop(ImageSource.camera),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('Choose from gallery'),
            onTap: () => Navigator.of(sheetContext).pop(ImageSource.gallery),
          ),
        ],
      ),
    ),
  );
  if (source == null) return null;
  return ImagePicker().pickImage(source: source, imageQuality: 80, maxWidth: 1600);
}

class NewTicketScreen extends ConsumerStatefulWidget {
  const NewTicketScreen({super.key, this.orderId});

  /// Set when opened from an order ("Get help with this order").
  final int? orderId;

  @override
  ConsumerState<NewTicketScreen> createState() => _NewTicketScreenState();
}

class _NewTicketScreenState extends ConsumerState<NewTicketScreen> {
  final _form = GlobalKey<FormState>();
  final _subject = TextEditingController();
  final _message = TextEditingController();
  late String _category = widget.orderId == null ? 'OTHER' : 'ORDER';
  XFile? _photo;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    if (widget.orderId != null) _subject.text = 'Help with order #${widget.orderId}';
  }

  @override
  void dispose() {
    _subject.dispose();
    _message.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _sending = true);
    try {
      final ticket = await ref.read(apiProvider).openTicket(
            subject: _subject.text.trim(),
            category: _category,
            message: _message.text.trim(),
            orderId: widget.orderId,
            photoPath: _photo?.path,
          );
      ref.invalidate(myTicketsProvider);
      if (!mounted) return;
      showSnack(context, "Sent. We'll reply here and notify you.");
      context.pushReplacement('${supportPath(ref)}/${ticket.id}');
    } catch (e) {
      if (mounted) showSnack(context, e, error: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Contact support')),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            if (widget.orderId != null) ...[
              Pill('About order #${widget.orderId}',
                  color: AppColors.green, background: AppColors.greenSoft, dot: false),
              const SizedBox(height: 12),
            ],
            const Text('What is it about?', style: TextStyle(color: AppColors.muted, fontSize: 13)),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: _category,
              isExpanded: true,
              icon: const Icon(Icons.keyboard_arrow_down_rounded),
              items: [
                for (final (code, label) in ticketCategories)
                  DropdownMenuItem(value: code, child: Text(label)),
              ],
              onChanged: (v) => setState(() => _category = v ?? _category),
            ),
            const SizedBox(height: 18),
            const Text('Subject', style: TextStyle(color: AppColors.muted, fontSize: 13)),
            const SizedBox(height: 8),
            TextFormField(
              controller: _subject,
              textCapitalization: TextCapitalization.sentences,
              maxLength: 150,
              decoration: const InputDecoration(hintText: 'e.g. My tomatoes were missing', counterText: ''),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Add a short subject' : null,
            ),
            const SizedBox(height: 18),
            const Text('Message', style: TextStyle(color: AppColors.muted, fontSize: 13)),
            const SizedBox(height: 8),
            TextFormField(
              controller: _message,
              minLines: 5,
              maxLines: 10,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(hintText: 'Tell us what happened'),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Tell us what happened' : null,
            ),
            const SizedBox(height: 12),
            if (_photo != null)
              Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(kRadius),
                    child: Image.file(File(_photo!.path), width: 64, height: 64, fit: BoxFit.cover),
                  ),
                  TextButton(
                    onPressed: () => setState(() => _photo = null),
                    child: const Text('Remove photo'),
                  ),
                ],
              )
            else
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () async {
                    final picked = await pickSupportPhoto(context);
                    if (picked != null) setState(() => _photo = picked);
                  },
                  icon: const Icon(Icons.add_a_photo_outlined),
                  label: const Text('Add a photo (optional)'),
                ),
              ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: PrimaryButton(label: 'Send', loading: _sending, onPressed: _send),
        ),
      ),
    );
  }
}

// -------------------------------------------------------------- one ticket

/// The conversation with Oyuki support, with a reply box at the bottom.
class TicketScreen extends ConsumerStatefulWidget {
  const TicketScreen({super.key, required this.ticketId});
  final int ticketId;

  @override
  ConsumerState<TicketScreen> createState() => _TicketScreenState();
}

class _TicketScreenState extends ConsumerState<TicketScreen> {
  final _reply = TextEditingController();
  XFile? _photo;
  bool _sending = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    // Pick up staff replies while the screen is open.
    _timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) ref.invalidate(ticketProvider(widget.ticketId));
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _reply.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _reply.text.trim();
    if (text.isEmpty) {
      showSnack(context, 'Write a message first', error: true);
      return;
    }
    setState(() => _sending = true);
    try {
      await ref.read(apiProvider).replyToTicket(widget.ticketId, text, photoPath: _photo?.path);
      _reply.clear();
      setState(() => _photo = null);
      ref.invalidate(ticketProvider(widget.ticketId));
      ref.invalidate(myTicketsProvider);
    } catch (e) {
      if (mounted) showSnack(context, e, error: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _close() async {
    final ok = await confirmDialog(
      context,
      title: 'Close this ticket?',
      message: 'Do this once your problem is solved. You can still reply later to open it again.',
      confirmLabel: 'Close ticket',
    );
    if (!ok) return;
    try {
      await ref.read(apiProvider).closeTicket(widget.ticketId);
      ref.invalidate(ticketProvider(widget.ticketId));
      ref.invalidate(myTicketsProvider);
    } catch (e) {
      if (mounted) showSnack(context, e, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ticket = ref.watch(ticketProvider(widget.ticketId));
    final t = ticket.asData?.value;

    return Scaffold(
      appBar: AppBar(
        title: Text(t == null ? 'Support' : '#${t.id} ${t.subject}', overflow: TextOverflow.ellipsis),
        actions: [
          if (t != null && !t.isClosed)
            TextButton(onPressed: _close, child: const Text('Close')),
        ],
      ),
      body: asyncView(
        ticket,
        onRetry: () => ref.invalidate(ticketProvider(widget.ticketId)),
        data: (t) => RefreshIndicator(
          onRefresh: () => ref.refresh(ticketProvider(widget.ticketId).future),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            children: [
              Row(
                children: [
                  TicketStatusPill(t.status),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      [ticketCategoryLabel(t.category), if (t.orderId != null) 'Order #${t.orderId}'].join(' · '),
                      style: const TextStyle(color: AppColors.muted, fontSize: 13),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              for (final m in t.messages) _Bubble(message: m),
              if (t.isClosed)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text(
                    'This ticket is closed. Send a message to open it again.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.muted, fontSize: 13),
                  ),
                )
              else if (t.status == 'OPEN')
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text(
                    "We've got your message. You'll get a notification when we reply.",
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.muted, fontSize: 13),
                  ),
                ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: t == null
          ? null
          : SafeArea(
              child: Padding(
                padding: EdgeInsets.fromLTRB(12, 8, 12, 8 + MediaQuery.of(context).viewInsets.bottom),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_photo != null)
                      Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(kRadius),
                            child: Image.file(File(_photo!.path), width: 48, height: 48, fit: BoxFit.cover),
                          ),
                          IconButton(
                            tooltip: 'Remove photo',
                            onPressed: () => setState(() => _photo = null),
                            icon: const Icon(Icons.close_rounded, size: 18),
                          ),
                        ],
                      ),
                    Row(
                      children: [
                        IconButton(
                          tooltip: 'Add a photo',
                          onPressed: () async {
                            final picked = await pickSupportPhoto(context);
                            if (picked != null) setState(() => _photo = picked);
                          },
                          icon: const Icon(Icons.add_a_photo_outlined, color: AppColors.green),
                        ),
                        Expanded(
                          child: TextField(
                            controller: _reply,
                            minLines: 1,
                            maxLines: 4,
                            textCapitalization: TextCapitalization.sentences,
                            decoration: const InputDecoration(hintText: 'Write a message'),
                          ),
                        ),
                        const SizedBox(width: 6),
                        IconButton.filled(
                          tooltip: 'Send',
                          onPressed: _sending ? null : _send,
                          icon: _sending
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                )
                              : const Icon(Icons.send_rounded),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.message});
  final TicketMessage message;

  @override
  Widget build(BuildContext context) {
    final mine = !message.fromStaff;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.78),
        child: Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
          decoration: BoxDecoration(
            color: mine ? AppColors.green : AppColors.field,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(14),
              topRight: const Radius.circular(14),
              bottomLeft: Radius.circular(mine ? 14 : 2),
              bottomRight: Radius.circular(mine ? 2 : 14),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!mine)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(message.senderName,
                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12, color: AppColors.green)),
                ),
              if (message.attachment != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: GestureDetector(
                    onTap: () => showDialog<void>(
                      context: context,
                      builder: (dialogContext) => Dialog(
                        insetPadding: const EdgeInsets.all(16),
                        clipBehavior: Clip.antiAlias,
                        child: GestureDetector(
                          onTap: () => Navigator.of(dialogContext).pop(),
                          child: InteractiveViewer(
                            child: NetImage(message.attachment, radius: 0, fit: BoxFit.contain),
                          ),
                        ),
                      ),
                    ),
                    child: NetImage(message.attachment, width: 180, height: 140, radius: kRadius),
                  ),
                ),
              Text(message.body,
                  style: TextStyle(color: mine ? Colors.white : AppColors.ink, height: 1.35)),
              const SizedBox(height: 4),
              Text(
                formatDateTime(message.createdAt),
                style: TextStyle(fontSize: 11, color: mine ? Colors.white70 : AppColors.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------- Oyuki Assistant

/// Card that opens the assistant, shown at the top of Support.
class _AssistantCard extends ConsumerWidget {
  const _AssistantCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final home = ref.read(authProvider).user?.homePath ?? '';
    return AppCard(
      color: AppColors.greenSoft,
      onTap: () => context.push('$home/chat'),
      child: const Row(
        children: [
          CircleAvatar(
            radius: 20,
            backgroundColor: AppColors.green,
            child: Icon(Icons.support_agent_rounded, color: Colors.white),
          ),
          SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Chat with Oyuki Assistant', style: TextStyle(fontWeight: FontWeight.w600)),
                SizedBox(height: 2),
                Text('Quick answers, or get passed to a person',
                    style: TextStyle(color: AppColors.muted, fontSize: 12)),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: AppColors.green),
        ],
      ),
    );
  }
}

/// Chat with the Oyuki Assistant. Its answers come from the server
/// (support/chatbot.py, a simple placeholder for now). "Talk to a person"
/// turns the conversation into a support ticket.
class AssistantChatScreen extends ConsumerStatefulWidget {
  const AssistantChatScreen({super.key, this.orderId});

  /// Set when opened from an order, so a hand-off ticket is linked to it.
  final int? orderId;

  @override
  ConsumerState<AssistantChatScreen> createState() => _AssistantChatScreenState();
}

class _AssistantChatScreenState extends ConsumerState<AssistantChatScreen> {
  static const _talkToPerson = 'Talk to a person';

  final _input = TextEditingController();
  final _scroll = ScrollController();
  final List<ChatTurn> _turns = [];
  List<String> _suggestions = const [];
  bool _thinking = false;
  bool _handingOff = false;

  @override
  void initState() {
    super.initState();
    // An empty message gets the greeting.
    WidgetsBinding.instance.addPostFrameCallback((_) => _ask(''));
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
      }
    });
  }

  Future<void> _ask(String text) async {
    final message = text.trim();
    if (message == _talkToPerson) return _handOff();
    if (_thinking) return;
    final history = List<ChatTurn>.of(_turns);
    setState(() {
      if (message.isNotEmpty) _turns.add(ChatTurn(fromUser: true, text: message));
      _suggestions = const [];
      _thinking = true;
    });
    _input.clear();
    _scrollToEnd();
    try {
      final answer = await ref.read(apiProvider).askAssistant(message, history);
      if (!mounted) return;
      setState(() {
        _turns.add(ChatTurn(fromUser: false, text: answer.reply));
        _suggestions = answer.offerHandoff && !answer.suggestions.contains(_talkToPerson)
            ? [...answer.suggestions, _talkToPerson]
            : answer.suggestions;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _turns.add(const ChatTurn(
          fromUser: false,
          text: "Sorry, I couldn't reach Oyuki just now. Check your connection and try again.",
        ));
        _suggestions = const [_talkToPerson];
      });
    } finally {
      if (mounted) setState(() => _thinking = false);
      _scrollToEnd();
    }
  }

  Future<void> _handOff() async {
    if (_handingOff) return;
    final ok = await confirmDialog(
      context,
      title: 'Talk to a person?',
      message: 'We\'ll send this chat to the Oyuki support team. They reply in Support, '
          'and you get a notification.',
      confirmLabel: 'Send to support',
    );
    if (!ok || !mounted) return;
    setState(() => _handingOff = true);
    try {
      final turns = _turns.isEmpty || !_turns.any((t) => t.fromUser)
          ? [..._turns, const ChatTurn(fromUser: true, text: 'I would like to talk to a person.')]
          : _turns;
      final ticket = await ref.read(apiProvider).handOffChat(turns, orderId: widget.orderId);
      ref.invalidate(myTicketsProvider);
      if (!mounted) return;
      showSnack(context, 'Sent to support. They will reply here.');
      context.pushReplacement('${supportPath(ref)}/${ticket.id}');
    } catch (e) {
      if (mounted) showSnack(context, e, error: true);
    } finally {
      if (mounted) setState(() => _handingOff = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Oyuki Assistant'),
            Text('Automated help · a person can take over',
                style: TextStyle(fontSize: 12, color: AppColors.muted, fontWeight: FontWeight.w400)),
          ],
        ),
        actions: [
          TextButton(
            onPressed: _handingOff ? null : _handOff,
            child: const Text('Talk to a person'),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              children: [
                for (final t in _turns) _ChatBubble(turn: t),
                if (_thinking)
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: EdgeInsets.only(bottom: 10),
                      child: Text('Assistant is typing...',
                          style: TextStyle(color: AppColors.muted, fontSize: 13)),
                    ),
                  ),
              ],
            ),
          ),
          if (_suggestions.isNotEmpty && !_thinking)
            SizedBox(
              height: 44,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                itemCount: _suggestions.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, i) => ActionChip(
                  label: Text(_suggestions[i]),
                  onPressed: () => _ask(_suggestions[i]),
                  backgroundColor: AppColors.greenSoft,
                  side: BorderSide.none,
                  labelStyle: const TextStyle(color: AppColors.green, fontSize: 13),
                ),
              ),
            ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _input,
                      minLines: 1,
                      maxLines: 4,
                      textCapitalization: TextCapitalization.sentences,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (v) => _ask(v),
                      decoration: const InputDecoration(hintText: 'Type your question'),
                    ),
                  ),
                  const SizedBox(width: 6),
                  IconButton.filled(
                    tooltip: 'Send',
                    onPressed: _thinking ? null : () => _ask(_input.text),
                    icon: const Icon(Icons.send_rounded),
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

class _ChatBubble extends StatelessWidget {
  const _ChatBubble({required this.turn});
  final ChatTurn turn;

  @override
  Widget build(BuildContext context) {
    final mine = turn.fromUser;
    final bubble = ConstrainedBox(
      constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.72),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: mine ? AppColors.green : AppColors.field,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(14),
            topRight: const Radius.circular(14),
            bottomLeft: Radius.circular(mine ? 14 : 2),
            bottomRight: Radius.circular(mine ? 2 : 14),
          ),
        ),
        child: Text(turn.text, style: TextStyle(color: mine ? Colors.white : AppColors.ink, height: 1.35)),
      ),
    );
    if (mine) return Align(alignment: Alignment.centerRight, child: bubble);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        const Padding(
          padding: EdgeInsets.only(right: 6, bottom: 10),
          child: CircleAvatar(
            radius: 14,
            backgroundColor: AppColors.green,
            child: Icon(Icons.support_agent_rounded, size: 16, color: Colors.white),
          ),
        ),
        Flexible(child: bubble),
      ],
    );
  }
}
