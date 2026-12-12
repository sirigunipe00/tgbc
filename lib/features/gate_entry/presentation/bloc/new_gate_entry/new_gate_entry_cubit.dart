import 'dart:convert';
import 'dart:io';
import 'package:intl/intl.dart';
import 'package:tgbc_app/core/core.dart';
import 'package:tgbc_app/features/gate_entry/data/gate_entry_repo.dart';
import 'package:tgbc_app/features/gate_entry/model/gate_entry.dart';
import 'package:tgbc_app/features/gate_entry/model/new_gate_entry_form.dart';

import 'package:dartz/dartz.dart';
import 'package:image/image.dart' as img;

import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:injectable/injectable.dart';

part 'new_gate_entry_cubit.freezed.dart';

enum GateEntryView { create, edit, completed }

@injectable
class NewGateEntryCubit extends AppBaseCubit<NewGateEntryState> {
  NewGateEntryCubit(this.repo) : super(NewGateEntryState.initial());

  final GateEntryRepo repo;
  String? _withTimestamp(File? file) {
    if (file == null) return null;

    final bytes = file.readAsBytesSync();
    final decoded = img.decodeImage(bytes);
    if (decoded == null) return base64Encode(bytes);
   final label = 'Captured On';
final timestamp =
    DateFormat('dd-MM-yyyy HH:mm:ss').format(DateTime.now());

final textLayer = img.Image(
  width: 500,
height: 120,
  numChannels: 4,
);

img.fill(textLayer, color: img.ColorRgba8(255,255,255,255),);

img.drawString(
  textLayer,
  'Captured On',
  font: img.arial48,
  x: 20,
  y: 10,
  color: img.ColorRgb8(0,0,0),
);

img.drawString(
  textLayer,
  timestamp,
  font: img.arial48,
  x: 20,
  y: 65,
  color: img.ColorRgb8(220, 20, 20),
);

final scaledTextLayer = img.copyResize(
  textLayer,
  width: (textLayer.width * 2.0).round(),
  height: (textLayer.height * 2.0).round(),
);

    final dstX = decoded.width - scaledTextLayer.width - 20;
    final dstY =
        (decoded.height - scaledTextLayer.height - 10).clamp(0, decoded.height);

    img.compositeImage(
      decoded,
      scaledTextLayer,
      dstX: dstX,
      dstY: dstY,
    );

    final jpgBytes = img.encodeJpg(decoded, quality: 80);
    return base64Encode(jpgBytes);
  }

  void onValueChanged({
    String? poNumber,
    String? vehicleNo,
    String? vendorInvNo,
    String? invoiceDate,
    String? invoiceQty,
    String? invoiceAmt,
    String? remarks,
    File? invoicePhoto,
    String? vendorName,
    File? vehiclePhoto,
    File? vehicleBackPhoto,
  }) {
    final form = state.form;
    final vendorInvPhoto = invoicePhoto.isNull
        ? form.vendorInvPhoto
        : _withTimestamp(invoicePhoto);
    final vehPhoto =
        vehiclePhoto.isNull ? form.vehiclePhoto : _withTimestamp(vehiclePhoto);
    final vehbackPhoto = vehicleBackPhoto.isNull
        ? form.vehicleBackPhoto
        : _withTimestamp(vehicleBackPhoto);

    final newForm = form.copyWith(
      poNumber: poNumber ?? form.poNumber,
      vehicleNo: vehicleNo ?? form.vehicleNo,
      vendorInvNo: vendorInvNo ?? form.vendorInvNo,
      invoiceDate: invoiceDate ?? form.invoiceDate,
      invoiceQty: invoiceQty ?? form.invoiceQty,
      vendorInvPhoto: vendorInvPhoto,
      suppplierName: vendorName ?? form.suppplierName,
      vehiclePhoto: vehPhoto,
      invoiceAmt: invoiceAmt ?? form.invoiceAmt,
      remarks: remarks ?? form.remarks,
      vehicleBackPhoto: vehbackPhoto,
    );
    emitSafeState(state.copyWith(form: newForm));
  }

  void initDetails(GateEntry? entry) {
    if (entry == null) return;
    final form = state.form;
    final updatedform = form.copyWith(
      name: entry.name,
      status: entry.status,
      entryDate: entry.entryDate,
      invoiceAmt: entry.invoiceAmt?.toString(),
      invoiceDate: entry.invoiceDate,
      invoiceQty: entry.invoiceQty?.toString(),
      poNumber: entry.poNumber,
      vehicleNo: entry.vehicleNo,
      vendorInvNo: entry.vendorInvNo,
      vehiclePhoto: entry.vehiclePhoto,
      vendorInvPhoto: entry.invoicePhoto,
      suppplierName: entry.supplierName,
      remarks: entry.remarks,
      vehicleBackPhoto: entry.vehicleBackPhoto,
    );

    final isSubmitted =
        StringUtils.equalsIgnoreCase(entry.status?.trim(), 'Submitted');
    final isCancelled =
        StringUtils.equalsIgnoreCase(entry.status?.trim(), 'Cancelled');
    final mode = (isSubmitted || isCancelled)
        ? GateEntryView.completed
        : GateEntryView.edit;
    emitSafeState(state.copyWith(form: updatedform, view: mode));
  }

  void clearVehiclePhoto() {
    final form = state.form.copyWith(vehiclePhoto: null);
    emitSafeState(state.copyWith(form: form));
  }

  void clearVehicleBackPhoto() {
    final form = state.form.copyWith(vehicleBackPhoto: null);
    emitSafeState(state.copyWith(form: form));
  }

  void clearInvPhoto() {
    final form = state.form.copyWith(vendorInvPhoto: null);
    emitSafeState(state.copyWith(form: form));
  }

  void save() async {
    final validation = _validate();
    return validation.fold(
      () async {
        emitSafeState(state.copyWith(isLoading: true, isSuccess: false));
        final nextMode = switch (state.view) {
          GateEntryView.create => GateEntryView.edit,
          GateEntryView.edit ||
          GateEntryView.completed =>
            GateEntryView.completed,
        };

        final status = switch (state.view) {
          GateEntryView.create => 'Draft',
          GateEntryView.edit || GateEntryView.completed => 'Submitted',
        };

        final response = state.view == GateEntryView.create
            ? await repo.createGateEntry(state.form)
            : await repo.submitGateEntry(state.form);
        return response.fold(
          (l) => emitSafeState(state.copyWith(isLoading: false, error: l)),
          (r) => emitSafeState(state.copyWith(
            isLoading: false,
            isSuccess: true,
            form: state.form.copyWith(name: r.first, status: status),
            successMsg: r.second,
            view: nextMode,
          )),
        );
      },
      _emitError,
    );
  }

  void _emitError(String error) {
    final failure = Failure(error: error, title: 'Missing Fields');
    emitSafeState(state.copyWith(error: failure, isLoading: false));
  }

  void errorHandled() {
    emitSafeState(state.copyWith(error: null, isLoading: false));
  }

  Option<String> _validate() {
    final form = state.form;
    if (form.poNumber.doesNotHaveValue) {
      return optionOf('Enter Purchase Order Document No.');
    } else if (form.vehicleNo.doesNotHaveValue) {
      return optionOf('Enter Vehcile Number');
    } else if (form.vehiclePhoto.doesNotHaveValue) {
      return optionOf('Capture Vehicle Front Photo');
    } else if (form.vehicleBackPhoto.doesNotHaveValue) {
      return optionOf('Capture Vehicle Back Photo');
    } else if (form.vendorInvPhoto.doesNotHaveValue) {
      return optionOf('Capture Vendor Invoice');
    } else if (form.vendorInvNo.doesNotHaveValue) {
      return optionOf('Enter Vendor Invoice No.');
    } else if (form.invoiceDate.doesNotHaveValue) {
      return optionOf('Enter Vendor Invoice Date');
    }
    return const None();
  }
}

@freezed
class NewGateEntryState with _$NewGateEntryState {
  const factory NewGateEntryState({
    required NewGateEntryForm form,
    required bool isLoading,
    required bool isSuccess,
    required GateEntryView view,
    Failure? error,
    String? successMsg,
  }) = _NewGateEntryState;

  factory NewGateEntryState.initial() {
    return NewGateEntryState(
      form: NewGateEntryForm(entryDate: DFU.friendlyFormat(DateTime.now())),
      view: GateEntryView.create,
      isLoading: false,
      isSuccess: false,
    );
  }
}
