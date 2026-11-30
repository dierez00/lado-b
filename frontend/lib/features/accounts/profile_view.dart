import 'package:material_ui/material_ui.dart';

import '../catalog/catalog_repository.dart';
import 'account_repository.dart';
import 'session_controller.dart';

class ProfileView extends StatelessWidget {
  const ProfileView({
    super.key,
    required this.session,
    required this.catalog,
    this.onFavorites,
    this.onReservations,
    this.onAdmin,
  });

  final SessionController session;
  final CatalogRepository catalog;
  final VoidCallback? onFavorites;
  final VoidCallback? onReservations;
  final VoidCallback? onAdmin;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) => switch (session.status) {
        SessionStatus.checking => const Center(
          child: CircularProgressIndicator(
            semanticsLabel: 'Checking your account',
          ),
        ),
        SessionStatus.retryRestore => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Profile', style: Theme.of(context).textTheme.headlineMedium),
            Text(session.error ?? 'Your account is unavailable.'),
            TextButton(
              onPressed: session.busy ? null : session.restore,
              child: const Text('Try again'),
            ),
          ],
        ),
        SessionStatus.signedOut => _AccessForm(session: session),
        SessionStatus.signedIn => _AccountForm(
          key: ValueKey(session.account!.id),
          session: session,
          account: session.account!,
          catalog: catalog,
          onFavorites: onFavorites,
          onReservations: onReservations,
          onAdmin: onAdmin,
        ),
      },
    );
  }
}

class _AccessForm extends StatefulWidget {
  const _AccessForm({required this.session});

  final SessionController session;

  @override
  State<_AccessForm> createState() => _AccessFormState();
}

class _AccessFormState extends State<_AccessForm> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _register = false;
  bool _obscure = true;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    await widget.session.authenticate(
      email: _email.text.trim(),
      password: _password.text,
      name: _register ? _name.text.trim() : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final session = widget.session;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            _register ? 'Create an account' : 'Sign in',
            style: theme.textTheme.headlineMedium,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Keep your genre preferences with your account. You can browse movies without signing in.',
        ),
        const SizedBox(height: 24),
        AutofillGroup(
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_register) ...[
                  TextFormField(
                    controller: _name,
                    enabled: !session.busy,
                    autofillHints: const [AutofillHints.name],
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Display name',
                    ),
                    validator: (value) => (value ?? '').trim().isEmpty
                        ? 'Enter a display name.'
                        : null,
                    maxLength: 100,
                  ),
                  const SizedBox(height: 12),
                ],
                TextFormField(
                  controller: _email,
                  enabled: !session.busy,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.email],
                  decoration: const InputDecoration(labelText: 'Email'),
                  validator: (value) =>
                      (value ?? '').trim().isEmpty ? 'Enter your email.' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _password,
                  enabled: !session.busy,
                  obscureText: _obscure,
                  autofillHints: [
                    _register
                        ? AutofillHints.newPassword
                        : AutofillHints.password,
                  ],
                  decoration: InputDecoration(
                    labelText: 'Password',
                    helperText: _register
                        ? 'Use at least 12 characters.'
                        : null,
                    suffixIcon: IconButton(
                      tooltip: _obscure ? 'Show password' : 'Hide password',
                      icon: Icon(
                        _obscure ? Icons.visibility : Icons.visibility_off,
                      ),
                      onPressed: () => setState(() => _obscure = !_obscure),
                    ),
                  ),
                  validator: (value) {
                    if ((value ?? '').isEmpty) return 'Enter your password.';
                    if (_register && value!.length < 12) {
                      return 'Use at least 12 characters.';
                    }
                    return null;
                  },
                  onFieldSubmitted: (_) => _submit(),
                ),
                const SizedBox(height: 20),
                if (session.error != null) _AccountError(session.error!),
                FilledButton(
                  onPressed: session.busy ? null : _submit,
                  child: Text(
                    session.busy
                        ? 'Please wait…'
                        : (_register ? 'Create account' : 'Sign in'),
                  ),
                ),
                TextButton(
                  onPressed: session.busy
                      ? null
                      : () {
                          _form.currentState?.reset();
                          _password.clear();
                          setState(() => _register = !_register);
                        },
                  child: Text(
                    _register
                        ? 'I already have an account'
                        : 'Create an account',
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _AccountForm extends StatefulWidget {
  const _AccountForm({
    super.key,
    required this.session,
    required this.account,
    required this.catalog,
    required this.onFavorites,
    required this.onReservations,
    required this.onAdmin,
  });

  final SessionController session;
  final Account account;
  final CatalogRepository catalog;
  final VoidCallback? onFavorites;
  final VoidCallback? onReservations;
  final VoidCallback? onAdmin;

  @override
  State<_AccountForm> createState() => _AccountFormState();
}

class _AccountFormState extends State<_AccountForm> {
  late final _name = TextEditingController(text: widget.account.displayName);
  late final _selected = widget.account.preferredGenreIds.toSet();
  late Future<List<Genre>> _genres;
  bool _submittedEmpty = false;

  @override
  void initState() {
    super.initState();
    _genres = widget.catalog.genres();
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save(bool canEditGenres) async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _submittedEmpty = true);
      return;
    }
    await widget.session.update(
      name,
      canEditGenres ? (_selected.toList()..sort()) : null,
    );
    if (mounted && widget.session.error == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Profile saved')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final session = widget.session;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text('Profile', style: theme.textTheme.headlineMedium),
        ),
        const SizedBox(height: 8),
        Text(widget.account.email),
        Text(
          widget.account.role == 'admin' ? 'Administrator' : 'Member',
          key: const ValueKey('account-role'),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _name,
          enabled: !session.busy,
          maxLength: 100,
          decoration: InputDecoration(
            labelText: 'Display name',
            errorText: _submittedEmpty ? 'Enter a display name.' : null,
          ),
          onChanged: (_) {
            if (_submittedEmpty) setState(() => _submittedEmpty = false);
          },
        ),
        const SizedBox(height: 16),
        Semantics(
          header: true,
          child: Text('Preferred genres', style: theme.textTheme.titleLarge),
        ),
        const SizedBox(height: 8),
        const Text('Choose the genres you want to see more often.'),
        const SizedBox(height: 8),
        FutureBuilder<List<Genre>>(
          future: _genres,
          builder: (context, snapshot) {
            final genres = snapshot.data;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (snapshot.connectionState != ConnectionState.done)
                  const LinearProgressIndicator(
                    semanticsLabel: 'Loading genres',
                  )
                else if (snapshot.hasError)
                  TextButton(
                    onPressed: () => setState(() {
                      _genres = widget.catalog.genres();
                    }),
                    child: const Text('Retry loading genres'),
                  )
                else if (genres?.isEmpty ?? true)
                  const Text('Genres are not available yet.')
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      for (final genre in genres!)
                        FilterChip(
                          label: Text(genre.name),
                          selected: _selected.contains(genre.id),
                          onSelected: session.busy
                              ? null
                              : (selected) => setState(() {
                                  if (selected) {
                                    _selected.add(genre.id);
                                  } else {
                                    _selected.remove(genre.id);
                                  }
                                }),
                        ),
                    ],
                  ),
                const SizedBox(height: 20),
                if (session.error != null) _AccountError(session.error!),
                FilledButton(
                  onPressed: session.busy
                      ? null
                      : () => _save(genres != null && genres.isNotEmpty),
                  child: const Text('Save profile'),
                ),
                if (widget.onFavorites != null)
                  OutlinedButton.icon(
                    onPressed: session.busy ? null : widget.onFavorites,
                    icon: const Icon(Icons.favorite_outline),
                    label: const Text('Favorites'),
                  ),
                if (widget.onReservations != null)
                  OutlinedButton.icon(
                    onPressed: session.busy ? null : widget.onReservations,
                    icon: const Icon(Icons.event_seat_outlined),
                    label: const Text('Reservations'),
                  ),
                if (widget.onAdmin != null && session.account?.role == 'admin')
                  OutlinedButton.icon(
                    onPressed: session.busy ? null : widget.onAdmin,
                    icon: const Icon(Icons.settings_outlined),
                    label: const Text('Cinema management'),
                  ),
                TextButton(
                  onPressed: session.busy ? null : session.signOut,
                  child: const Text('Sign out'),
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _AccountError extends StatelessWidget {
  const _AccountError(this.message);
  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Semantics(
        liveRegion: true,
        child: Text(
          message,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
      ),
    );
  }
}

Future<bool> requireSignIn(
  BuildContext context,
  SessionController session,
) async {
  if (session.status == SessionStatus.signedIn) return true;
  final result = await Navigator.of(context).push<bool>(
    MaterialPageRoute(builder: (_) => _SignInPrompt(session: session)),
  );
  return result == true && session.status == SessionStatus.signedIn;
}

class _SignInPrompt extends StatefulWidget {
  const _SignInPrompt({required this.session});

  final SessionController session;

  @override
  State<_SignInPrompt> createState() => _SignInPromptState();
}

class _SignInPromptState extends State<_SignInPrompt> {
  @override
  void initState() {
    super.initState();
    widget.session.addListener(_sessionChanged);
  }

  void _sessionChanged() {
    if (widget.session.status == SessionStatus.signedIn &&
        ModalRoute.of(context)?.isCurrent == true) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  void dispose() {
    widget.session.removeListener(_sessionChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Your account')),
    body: SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              ListenableBuilder(
                listenable: widget.session,
                builder: (_, _) => _AccessForm(session: widget.session),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
