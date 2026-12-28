import 'package:material_ui/material_ui.dart';

import '../../app/services.dart';
import '../../app/ui.dart';
import '../../config/app_config.dart';
import '../../models/emergency_contact.dart';
import '../wearer_store.dart';
import 'wearer_home.dart';

class ContactsScreen extends StatelessWidget {
  const ContactsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = AppServices.of(context).session.store;
    void add() => openScreen(context, const ContactForm());
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final contacts = store.contacts;
        final full = contacts.length >= WearerStore.maxContacts;
        return Scaffold(
          appBar: AppBar(title: const Text('Emergency contacts')),
          floatingActionButton: contacts.isEmpty || full
              ? null
              : FloatingActionButton.extended(
                  onPressed: add,
                  icon: const Icon(Icons.person_add_alt_1_rounded),
                  label: const Text('Add contact'),
                ),
          body: contacts.isEmpty
              ? PageBody(children: [
                  Notice(
                    icon: Icons.group_add_rounded,
                    title: 'Nobody to alert yet',
                    text: 'Add the people who should get an SMS if you fall '
                        'or press SOS.',
                    action: 'Add contact',
                    onAction: add,
                  ),
                ])
              : Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 600),
                    child: ReorderableListView.builder(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 110),
                      buildDefaultDragHandles: false,
                      header: Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(
                          full
                              ? 'You have the most contacts StepSecure allows.'
                              : 'Everyone here gets the SMS, from the top '
                                  'down. Drag to change the order.',
                        ),
                      ),
                      itemCount: contacts.length,
                      onReorderItem: store.moveContact,
                      itemBuilder: (context, i) => _ContactTile(
                        key: ValueKey(contacts[i].id),
                        contact: contacts[i],
                        index: i,
                      ),
                    ),
                  ),
                ),
        );
      },
    );
  }
}

class _ContactTile extends StatelessWidget {
  const _ContactTile({super.key, required this.contact, required this.index});
  final EmergencyContact contact;
  final int index;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Panel(
          padding: const EdgeInsets.fromLTRB(18, 14, 6, 14),
          onTap: () => openScreen(context, ContactForm(contact: contact)),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(contact.name,
                        style: Theme.of(context).textTheme.titleMedium),
                    Text(
                      [
                        contact.phone,
                        if (contact.relation.isNotEmpty) contact.relation,
                        if (index == 0) 'first',
                      ].join(', '),
                      style: TextStyle(
                          color:
                              Theme.of(context).colorScheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              ReorderableDragStartListener(
                index: index,
                child: Semantics(
                  label: 'Drag to reorder ${contact.name}',
                  child: const Padding(
                    padding: EdgeInsets.all(12),
                    child: Icon(Icons.drag_indicator_rounded),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
}

/// Adds a contact, or edits [contact].
class ContactForm extends StatefulWidget {
  const ContactForm({super.key, this.contact});
  final EmergencyContact? contact;

  @override
  State<ContactForm> createState() => _ContactFormState();
}

class _ContactFormState extends State<ContactForm> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.contact?.name);
  late final _phone = TextEditingController(text: widget.contact?.phone);
  late final _relation = TextEditingController(text: widget.contact?.relation);

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _relation.dispose();
    super.dispose();
  }

  static String? _normalize(String raw) => EmergencyContact.normalizePhone(raw,
      defaultCountryCode: AppConfig.defaultCountryCode);

  String? _checkPhone(String? value) {
    final number = _normalize(value ?? '');
    // The shortest country and subscriber numbers together are 8 digits, but
    // one that got our default code needs a full national number.
    final typedCode = RegExp(r'^\s*(\+|00)').hasMatch(value ?? '');
    if (number == null || (!typedCode && number.length < 12)) {
      return 'Enter a full mobile number';
    }
    final taken = AppServices.of(context).session.store.contacts.any(
        (c) => c.phone == number && c.id != widget.contact?.id);
    return taken ? 'You already have a contact with this number' : null;
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    final store = AppServices.of(context).session.store;
    final contact = EmergencyContact(
      id: widget.contact?.id ?? '',
      name: _name.text.trim(),
      phone: _normalize(_phone.text)!,
      relation: _relation.text.trim(),
      priority: widget.contact?.priority ?? 0,
    );
    store.saveContact(contact);
    showMessage(context, '${contact.name} saved.');
    Navigator.pop(context);
  }

  Future<void> _delete() async {
    final contact = widget.contact!;
    final store = AppServices.of(context).session.store;
    if (!await confirm(
      context,
      title: 'Remove ${contact.name}?',
      text: 'They will no longer get an SMS in an emergency.',
      action: 'Remove',
    )) {
      return;
    }
    store.deleteContact(contact.id);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: Text(widget.contact == null ? 'Add contact' : 'Edit contact'),
          actions: [
            if (widget.contact != null)
              IconButton(
                tooltip: 'Remove contact',
                icon: const Icon(Icons.delete_outline_rounded),
                onPressed: _delete,
              ),
            const SizedBox(width: 8),
          ],
        ),
        body: PageBody(
          children: [
            Form(
              key: _form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    controller: _name,
                    maxLength: 60,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.next,
                    validator: (v) =>
                        (v ?? '').trim().isEmpty ? 'Enter their name' : null,
                    decoration: const InputDecoration(
                        labelText: 'Name', counterText: ''),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _phone,
                    keyboardType: TextInputType.phone,
                    textInputAction: TextInputAction.next,
                    validator: _checkPhone,
                    decoration: const InputDecoration(
                      labelText: 'Mobile number',
                      helperText: 'Without a country code we add '
                          '${AppConfig.defaultCountryCode}',
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _relation,
                    maxLength: 40,
                    textCapitalization: TextCapitalization.sentences,
                    onFieldSubmitted: (_) => _save(),
                    decoration: const InputDecoration(
                      labelText: 'Relation (optional)',
                      hintText: 'Daughter, neighbour, doctor',
                      counterText: '',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Let them know that you added them. They can get a test SMS '
              'from Settings.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 24),
            BusyButton(label: 'Save', onPressed: _save),
          ],
        ),
      );
}
