import 'package:flutter/material.dart';
import 'package:appwrite/appwrite.dart';
import 'dart:async';

// Updated PollOption to be a simple string from the database
class Poll {
  final String documentId;
  final String question;
  final List<String> options;
  final List<int> votes; // To hold the vote count for each option
  bool hasVoted;
  final String ownerId;
  final DateTime? endsAt; // when the poll ends

  Poll({
    required this.documentId,
    required this.question,
    required this.options,
    required this.votes,
    this.hasVoted = false,
    this.ownerId = '',
    this.endsAt,
  });

  bool get isEnded => endsAt != null && DateTime.now().isAfter(endsAt!);
  bool get isVisible =>
      !isEnded || (endsAt != null && DateTime.now().difference(endsAt!).inDays <= 3);
}

class PollsScreen extends StatefulWidget {
  final Client client;
  const PollsScreen({Key? key, required this.client}) : super(key: key);

  @override
  _PollsScreenState createState() => _PollsScreenState();
}

class _PollsScreenState extends State<PollsScreen> {
  late final Databases databases;
  late final Account account;
  String? _currentUserId;
  bool _isLoading = true;
  List<Poll> _polls = [];

  // --- IMPORTANT: FILL IN THESE IDs ---
  final String databaseId = '68aa187c00265475d0d5';
  final String pollsCollectionId = '68acba99002dd80d5e4f';
  final String votesCollectionId = '68acbb6f001d9b69aee8';

  @override
  void initState() {
    super.initState();
    databases = Databases(widget.client);
    account = Account(widget.client);
    _fetchPolls();
    _startTicker();
  }

  Timer? _ticker;
  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      // Only rebuild if there is at least one active poll
      final hasActive = _polls.any((p) => p.endsAt != null && !p.isEnded);
      if (hasActive) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Future<void> _fetchPolls() async {
    try {
      final user = await account.get();
      _currentUserId = user.$id;

  final pollsResult = await databases.listDocuments(
        databaseId: databaseId,
        collectionId: pollsCollectionId,
      );

      List<Poll> fetchedPolls = [];
      for (var pollDoc in pollsResult.documents) {
        final votesResult = await databases.listDocuments(
          databaseId: databaseId,
          collectionId: votesCollectionId,
          queries: [Query.equal('pollId', pollDoc.$id)],
        );

        final List<dynamic> rawOptions = pollDoc.data['options'] ?? [];
        List<String> options = rawOptions.map((e) => e.toString()).toList();
        List<int> voteCounts = List<int>.filled(options.length, 0);
        bool userHasVoted = false;

        for (var voteDoc in votesResult.documents) {
          int optionIndex = (voteDoc.data['optionIndex'] as num).toInt();
          if (optionIndex >= 0 && optionIndex < voteCounts.length) {
            voteCounts[optionIndex]++;
          }
          if (voteDoc.data['userId'] == _currentUserId) {
            userHasVoted = true;
          }
        }

        // owner and end time
        final ownerId = (pollDoc.data['ownerId'] ?? '') as String;
        DateTime? endsAt;
        if (pollDoc.data['endsAt'] != null) {
          try { endsAt = DateTime.parse(pollDoc.data['endsAt']); } catch (_) {}
        } else if (pollDoc.data['durationDays'] != null) {
          try {
            final days = (pollDoc.data['durationDays'] as num).toInt().clamp(1, 7);
            final createdAt = DateTime.tryParse(pollDoc.$createdAt) ?? DateTime.now();
            endsAt = createdAt.add(Duration(days: days));
          } catch (_) {}
        }

        final poll = Poll(
          documentId: pollDoc.$id,
          question: pollDoc.data['question'] ?? 'Untitled',
          options: options,
          votes: voteCounts,
          hasVoted: userHasVoted,
          ownerId: ownerId,
          endsAt: endsAt,
        );

        if (poll.isVisible) {
          fetchedPolls.add(poll);
        }
      }
      if (mounted) {
        setState(() {
          _polls = fetchedPolls;
          _isLoading = false;
        });
      }
    } on AppwriteException catch (e) {
      print(e.message);
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _vote(Poll poll, int optionIndex) async {
    if (poll.hasVoted || _currentUserId == null || poll.isEnded) return;

    try {
      await databases.createDocument(
        databaseId: databaseId,
        collectionId: votesCollectionId,
        documentId: ID.unique(),
        data: {
          'pollId': poll.documentId,
          'optionIndex': optionIndex,
          'userId': _currentUserId,
        },
      );
      _fetchPolls(); // Refresh data to show new vote
    } on AppwriteException catch (e) {
      print(e.message);
    }
  }

  Future<void> _createPollDialog() async {
    final questionCtl = TextEditingController();
    final optionCtl = TextEditingController();
    List<String> options = [];
    int durationDays = 1;

    await showDialog(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (context, setStateSB) => AlertDialog(
          title: const Text('Create Poll'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: questionCtl, decoration: const InputDecoration(labelText: 'Question')),
              Row(
                children: [
                  Expanded(child: TextField(controller: optionCtl, decoration: const InputDecoration(labelText: 'Add option'))),
                  IconButton(
                    icon: const Icon(Icons.add),
                    onPressed: () {
                      if (optionCtl.text.trim().isEmpty) return;
                      setStateSB(() {
                        options.add(optionCtl.text.trim());
                        optionCtl.clear();
                      });
                    },
                  )
                ],
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: Wrap(
                  spacing: 8,
                  children: options.map((o) => Chip(label: Text(o))).toList(),
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<int?>(
                decoration: const InputDecoration(labelText: 'Duration (days)', border: OutlineInputBorder()),
                value: durationDays,
                items: [for (int d = 1; d <= 7; d++) DropdownMenuItem<int?>(value: d, child: Text('$d day${d>1?'s':''}'))],
                onChanged: (int? v) => setStateSB(() { if (v != null) durationDays = v; }),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                if (questionCtl.text.trim().isEmpty || options.length < 2) return;
                final dataFull = {
                  'question': questionCtl.text.trim(),
                  'options': options,
                  'ownerId': _currentUserId,
                  'durationDays': durationDays,
                  'endsAt': DateTime.now().add(Duration(days: durationDays)).toIso8601String(),
                };
                try {
                  await databases.createDocument(
                    databaseId: databaseId,
                    collectionId: pollsCollectionId,
                    documentId: ID.unique(),
                    data: dataFull,
                  );
                  if (mounted) Navigator.pop(context);
                  _fetchPolls();
                } on AppwriteException catch (e) {
                  // Fallback if schema isn't updated yet
                  if ((e.message ?? '').contains('Unknown attribute')) {
                    try {
                      await databases.createDocument(
                        databaseId: databaseId,
                        collectionId: pollsCollectionId,
                        documentId: ID.unique(),
                        data: {
                          'question': questionCtl.text.trim(),
                          'options': options,
                        },
                      );
                      if (mounted) {
                        Navigator.pop(context);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Poll created without owner/duration. Add attributes ownerId/durationDays/endsAt in Appwrite to enable full features.')),
                        );
                      }
                      _fetchPolls();
                    } on AppwriteException catch (e2) {
                      print(e2.message);
                    }
                  } else {
                    print(e.message);
                  }
                }
              },
              child: const Text('Create'),
            )
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const Text('Polls'),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black87,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.help_outline),
            tooltip: 'How this works',
            onPressed: () {
              showDialog(
                context: context,
                builder: (_) => AlertDialog(
                  title: const Text('Polls help'),
                  content: const Text(
                    '- Owners can swipe a poll to delete it (and its votes) or long-press to edit.\n'
                    '- Set duration from 1–7 days when creating/editing.\n'
                    '- You can vote until the countdown ends.\n'
                    '- After it ends, the winning option is highlighted and the poll stays visible for 3 days.'
                  ),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(context), child: const Text('Got it')),
                  ],
                ),
              );
            },
          )
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _polls.isEmpty
              ? const Center(child: Text('No polls available right now.'))
              : ListView.builder(
                  padding: const EdgeInsets.all(16.0),
                  itemCount: _polls.length,
                  itemBuilder: (context, index) {
                    final poll = _polls[index];
                    final card = _buildPollCard(poll);
                    final isOwner = poll.ownerId.isNotEmpty && poll.ownerId == _currentUserId;
                    if (!isOwner) return card;
                    return Dismissible(
                      key: ValueKey(poll.documentId),
                      background: Container(
                        color: Colors.red.shade100,
                        alignment: Alignment.centerLeft,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: const Icon(Icons.delete_outline, color: Colors.red),
                      ),
                      secondaryBackground: Container(
                        color: Colors.red.shade100,
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: const Icon(Icons.delete_outline, color: Colors.red),
                      ),
                      confirmDismiss: (_) async {
                        final ok = await showDialog<bool>(
                          context: context,
                          builder: (_) => AlertDialog(
                            title: const Text('Delete poll?'),
                            content: const Text('This will remove the poll and all its votes.'),
                            actions: [
                              TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
                              ElevatedButton(onPressed: () => Navigator.pop(context, true), style: ElevatedButton.styleFrom(backgroundColor: Colors.red), child: const Text('Delete')),
                            ],
                          ),
                        );
                        if (ok == true) {
                          try {
                            final votesResult = await databases.listDocuments(
                              databaseId: databaseId,
                              collectionId: votesCollectionId,
                              queries: [Query.equal('pollId', poll.documentId)],
                            );
                            for (final v in votesResult.documents) {
                              await databases.deleteDocument(
                                databaseId: databaseId,
                                collectionId: votesCollectionId,
                                documentId: v.$id,
                              );
                            }
                            await databases.deleteDocument(
                              databaseId: databaseId,
                              collectionId: pollsCollectionId,
                              documentId: poll.documentId,
                            );
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Poll deleted')));
                            }
                            _fetchPolls();
                            return true;
                          } on AppwriteException catch (e) {
                            print(e.message);
                            return false;
                          }
                        }
                        return false;
                      },
                      child: GestureDetector(
                        onLongPress: () => _editPollDialog(poll),
                        child: card,
                      ),
                    );
                  },
                ),
      floatingActionButton: FloatingActionButton(
        onPressed: _createPollDialog,
        backgroundColor: Colors.green,
        child: const Icon(Icons.add),
      ),
    );
  }

  Widget _buildPollCard(Poll poll) {
    int totalVotes = poll.votes.fold(0, (sum, item) => sum + item);

    // If ended, highlight winning option
    int winningIndex = 0;
    if (poll.votes.isNotEmpty) {
      for (int i = 1; i < poll.votes.length; i++) {
        if (poll.votes[i] > poll.votes[winningIndex]) winningIndex = i;
      }
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 20.0),
      elevation: 4,
      shadowColor: Colors.black.withOpacity(0.1),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (poll.isEnded)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: Colors.orange.shade50, borderRadius: BorderRadius.circular(999)),
                child: const Text('Ended', style: TextStyle(color: Colors.orange, fontWeight: FontWeight.w600)),
              ),
            if (poll.isEnded) const SizedBox(height: 8),
            Text(
              poll.question,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            if (poll.endsAt != null && !poll.isEnded) ...[
              const SizedBox(height: 6),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.timer_outlined, size: 14, color: Colors.grey.shade600),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      'Ends in ${_formatRemaining(poll.endsAt!)}',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: Colors.grey.shade700, fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 16),
            for (int i = 0; i < poll.options.length; i++)
              poll.isEnded
                  ? _buildResultOption(
                      poll.options[i],
                      poll.votes[i],
                      totalVotes,
                      highlight: i == winningIndex,
                    )
                  : (poll.hasVoted
                      ? _buildResultOption(poll.options[i], poll.votes[i], totalVotes)
                      : _buildVotingOption(poll, poll.options[i], i)),
            const SizedBox(height: 8),
            Text(
              '$totalVotes votes',
              style: TextStyle(color: Colors.grey.shade600),
            ),
            if (poll.isEnded) ...[
              const SizedBox(height: 4),
              Text('Winning option: ${poll.options[winningIndex]}', style: const TextStyle(fontWeight: FontWeight.w600)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildVotingOption(Poll poll, String optionText, int index) {
    return InkWell(
      onTap: () => _vote(poll, index),
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4.0),
        padding: const EdgeInsets.all(12.0),
        decoration: BoxDecoration(
          border: Border.all(color: Colors.grey.shade300),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            const Icon(Icons.radio_button_unchecked, color: Colors.grey),
            const SizedBox(width: 12),
            Text(optionText),
          ],
        ),
      ),
    );
  }

  Widget _buildResultOption(String optionText, int voteCount, int totalVotes, {bool highlight = false}) {
    double percentage = totalVotes == 0 ? 0 : (voteCount / totalVotes);
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(optionText, style: TextStyle(fontWeight: highlight ? FontWeight.bold : FontWeight.w500)),
              Text(
                '${(percentage * 100).toStringAsFixed(0)}%',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const SizedBox(height: 8),
          LinearProgressIndicator(
            value: percentage,
            backgroundColor: Colors.grey.shade200,
            color: highlight ? Colors.orange : Colors.green,
          ),
        ],
      ),
    );
  }

  Future<void> _editPollDialog(Poll poll) async {
    final questionCtl = TextEditingController(text: poll.question);
    final optionCtl = TextEditingController();
    List<String> options = [...poll.options];
    int durationDays = poll.endsAt != null
        ? (poll.endsAt!.difference(DateTime.now()).inDays.clamp(0, 7))
        : 1;
  final votesCount = poll.votes.fold<int>(0, (a, b) => a + b);

    await showDialog(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (context, setStateSB) => AlertDialog(
          title: const Text('Edit Poll'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: questionCtl, decoration: const InputDecoration(labelText: 'Question')),
              const SizedBox(height: 8),
              if (votesCount == 0) ...[
                Row(
                  children: [
                    Expanded(child: TextField(controller: optionCtl, decoration: const InputDecoration(labelText: 'Add option'))),
                    IconButton(
                      icon: const Icon(Icons.add),
                      onPressed: () {
                        if (optionCtl.text.trim().isEmpty) return;
                        setStateSB(() {
                          options.add(optionCtl.text.trim());
                          optionCtl.clear();
                        });
                      },
                    )
                  ],
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Wrap(
                    spacing: 8,
                    children: options
                        .asMap()
                        .entries
                        .map((e) => Chip(label: Text(e.value)))
                        .toList(),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              DropdownButtonFormField<int?>(
                decoration: const InputDecoration(labelText: 'Duration (days)', border: OutlineInputBorder()),
                value: durationDays == 0 ? 1 : durationDays,
                items: [for (int d = 1; d <= 7; d++) DropdownMenuItem<int?>(value: d, child: Text('$d day${d>1?'s':''}'))],
                onChanged: (int? v) => setStateSB(() { if (v != null) durationDays = v; }),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                final data = {
                  'question': questionCtl.text.trim(),
                  if (votesCount == 0) 'options': options,
                  'endsAt': DateTime.now().add(Duration(days: durationDays)).toIso8601String(),
                  'durationDays': durationDays,
                };
                try {
                  await databases.updateDocument(
                    databaseId: databaseId,
                    collectionId: pollsCollectionId,
                    documentId: poll.documentId,
                    data: data,
                  );
                  if (mounted) Navigator.pop(context);
                  _fetchPolls();
                } on AppwriteException catch (e) {
                  if ((e.message ?? '').contains('Unknown attribute')) {
                    try {
                      await databases.updateDocument(
                        databaseId: databaseId,
                        collectionId: pollsCollectionId,
                        documentId: poll.documentId,
                        data: {
                          'question': questionCtl.text.trim(),
                          if (votesCount == 0) 'options': options,
                        },
                      );
                      if (mounted) {
                        Navigator.pop(context);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Saved without owner/duration. Add attributes in Appwrite to enable full features.')),
                        );
                      }
                      _fetchPolls();
                    } on AppwriteException catch (e2) {
                      print(e2.message);
                    }
                  } else {
                    print(e.message);
                  }
                }
              },
              child: const Text('Save'),
            )
          ],
        ),
      ),
    );
  }

  String _formatRemaining(DateTime end) {
    final now = DateTime.now();
    if (end.isBefore(now)) return '0s';
    final diff = end.difference(now);
    final days = diff.inDays;
    final hours = diff.inHours % 24;
    final minutes = diff.inMinutes % 60;
    final seconds = diff.inSeconds % 60;
    if (days > 0) return '${days}d ${hours.toString().padLeft(2, '0')}h';
    if (hours > 0) return '${hours}h ${minutes.toString().padLeft(2, '0')}m';
    if (minutes > 0) return '${minutes}m ${seconds.toString().padLeft(2, '0')}s';
    return '${seconds}s';
  }
}