/* AUTOMATICALLY GENERATED CODE DO NOT MODIFY */
/*   To generate run: "serverpod generate"    */

// ignore_for_file: implementation_imports
// ignore_for_file: library_private_types_in_public_api
// ignore_for_file: non_constant_identifier_names
// ignore_for_file: public_member_api_docs
// ignore_for_file: type_literal_in_constant_pattern
// ignore_for_file: use_super_parameters
// ignore_for_file: invalid_use_of_internal_member

// ignore_for_file: no_leading_underscores_for_library_prefixes
import 'package:serverpod_client/serverpod_client.dart' as _isc;

/// Kaam Karo plan returned by the Dart task planner (not a table).
abstract class TaskPlanResult
    implements _isc.SerializableModel, _isc.ProtocolSerialization {
  TaskPlanResult._({
    required this.action,
    required this.title,
    required this.steps,
    required this.safety,
    required this.spokenText,
    required this.params,
  });

  factory TaskPlanResult({
    required String action,
    required String title,
    required String steps,
    required String safety,
    required String spokenText,
    required String params,
  }) = _TaskPlanResultImpl;

  factory TaskPlanResult.fromJson(Map<String, dynamic> jsonSerialization) {
    return TaskPlanResult(
      action: jsonSerialization['action'] as String,
      title: jsonSerialization['title'] as String,
      steps: jsonSerialization['steps'] as String,
      safety: jsonSerialization['safety'] as String,
      spokenText: jsonSerialization['spokenText'] as String,
      params: jsonSerialization['params'] as String,
    );
  }

  String action;

  String title;

  String steps;

  String safety;

  String spokenText;

  String params;

  /// Returns a shallow copy of this [TaskPlanResult]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  TaskPlanResult copyWith({
    String? action,
    String? title,
    String? steps,
    String? safety,
    String? spokenText,
    String? params,
  });
  @override
  Map<String, dynamic> toJson() {
    return {
      '__className__': 'TaskPlanResult',
      'action': action,
      'title': title,
      'steps': steps,
      'safety': safety,
      'spokenText': spokenText,
      'params': params,
    };
  }

  @override
  Map<String, dynamic> toJsonForProtocol() {
    return {
      '__className__': 'TaskPlanResult',
      'action': action,
      'title': title,
      'steps': steps,
      'safety': safety,
      'spokenText': spokenText,
      'params': params,
    };
  }

  @override
  String toString() {
    return _isc.SerializationManager.encode(this);
  }
}

class _TaskPlanResultImpl extends TaskPlanResult {
  _TaskPlanResultImpl({
    required String action,
    required String title,
    required String steps,
    required String safety,
    required String spokenText,
    required String params,
  }) : super._(
         action: action,
         title: title,
         steps: steps,
         safety: safety,
         spokenText: spokenText,
         params: params,
       );

  /// Returns a shallow copy of this [TaskPlanResult]
  /// with some or all fields replaced by the given arguments.
  @_isc.useResult
  @override
  TaskPlanResult copyWith({
    String? action,
    String? title,
    String? steps,
    String? safety,
    String? spokenText,
    String? params,
  }) {
    return TaskPlanResult(
      action: action ?? this.action,
      title: title ?? this.title,
      steps: steps ?? this.steps,
      safety: safety ?? this.safety,
      spokenText: spokenText ?? this.spokenText,
      params: params ?? this.params,
    );
  }
}
