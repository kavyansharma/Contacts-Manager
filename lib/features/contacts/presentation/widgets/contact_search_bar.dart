import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/contacts_providers.dart';

/// Search bar connected to [ContactsNotifier.onSearchChanged] (350 ms debounce).
class ContactSearchBar extends ConsumerStatefulWidget {
  const ContactSearchBar({super.key});

  @override
  ConsumerState<ContactSearchBar> createState() => _ContactSearchBarState();
}

class _ContactSearchBarState extends ConsumerState<ContactSearchBar> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: ref.read(searchQueryProvider));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _clear() {
    _controller.clear();
    ref.read(contactsProvider.notifier).clearSearch();
  }

  @override
  Widget build(BuildContext context) {
    final query = ref.watch(searchQueryProvider);
    final isSearching = ref.watch(
      contactsProvider.select((state) => state.isSearching),
    );

    if (_controller.text != query) {
      _controller.value = TextEditingValue(
        text: query,
        selection: TextSelection.collapsed(offset: query.length),
      );
    }

    return TextField(
      key: const Key('contacts_search_field'),
      controller: _controller,
      textInputAction: TextInputAction.search,
      onChanged: (value) {
        ref.read(contactsProvider.notifier).onSearchChanged(value);
      },
      decoration: InputDecoration(
        hintText: 'Search by name or email',
        prefixIcon: const Icon(Icons.search),
        suffixIcon: query.isEmpty
            ? null
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (isSearching)
                    const Padding(
                      padding: EdgeInsets.only(right: 4),
                      child: SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  IconButton(
                    key: const Key('clear_search_button'),
                    tooltip: 'Clear search',
                    icon: const Icon(Icons.close),
                    onPressed: _clear,
                  ),
                ],
              ),
      ),
    );
  }
}
