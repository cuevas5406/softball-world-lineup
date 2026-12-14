import 'package:supabase_flutter/supabase_flutter.dart';

Future<dynamic> swlCallDocumentEdge(
  SupabaseClient client, Map<String, dynamic> values,
) async {
  try {
    final response = await client.functions.invoke('swl-document-edge', body: values);
    return response.data;
  } on FunctionException catch (error) {
    final details = error.details;
    throw PostgrestException(
      message: details is Map ? '${details['message']}' : 'PF_DOCUMENT_STORAGE_UNAVAILABLE',
      code: details is Map ? details['code']?.toString() : null,
    );
  }
}
