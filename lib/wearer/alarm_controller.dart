import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/emergency_contact.dart';
import 'activity_log.dart';
import 'alert_messages.dart';
import 'band/band_protocol.dart';
import 'phone_services.dart';
import 'wearer_store.dart';

enum AlarmPhase {
  idle,

  /// A fall was detected and the wearer can still cancel.
  countdown,
  sending,

  /// Sending finished. See [AlarmController.reached] for how it went.
  sent,
}

enum DeliveryState { waiting, sent, failed }

class ContactDelivery {
  ContactDelivery(this.contact);
  final EmergencyContact contact;
  DeliveryState state = DeliveryState.waiting;
}

/// Passes alerts to linked caregivers. Every method must return quickly and
/// never throw: the SMS path can't wait for, or fail because of, the internet.
abstract class AlertReporter {
  /// True if caregivers are linked, so an alert has somewhere to go.
  bool get hasCaregivers;
  void alertRaised(String alertId, AlarmKind kind, DateTime time);
  void smsFinished(String alertId, int reached, int total);
  void alertCancelled(String alertId);
}

/// Decides what happens after a fall or SOS. All alarm rules live here:
///
/// * A fall starts a countdown. The wearer can cancel on the band or phone.
/// * If nobody cancels, or on SOS, every contact gets an SMS.
/// * Failed messages are retried while the alarm is still open.
/// * Cancelling after sending tells the same people it was a false alarm.
/// * A demo alarm follows the same screens and contacts nobody.
class AlarmController extends ChangeNotifier {
  AlarmController({
    required this.phone,
    required this.store,
    required this.log,
    required this.reporter,
    required this.sendToBand,
    DateTime Function()? clock,
    this.retryDelays = const [
      Duration(seconds: 10),
      Duration(seconds: 30),
      Duration(seconds: 60),
    ],
  }) : _clock = clock ?? DateTime.now;

  static const int countdownSeconds = BandProtocol.cancelWindowSeconds;

  final PhoneServices phone;
  final WearerStore store;
  final ActivityLog log;
  final AlertReporter reporter;
  final Future<bool> Function(BandCommand command) sendToBand;
  final DateTime Function() _clock;
  final List<Duration> retryDelays;

  AlarmPhase _phase = AlarmPhase.idle;
  AlarmKind _kind = AlarmKind.fall;
  bool _demo = false;
  int _secondsLeft = 0;
  List<ContactDelivery> _deliveries = [];
  bool _locationFound = false;
  String? _alertId;
  Timer? _timer;
  Timer? _retryTimer;
  Future<PhoneLocation?>? _location;

  /// Goes up with every new or ended alarm, so a slow SMS result from an old
  /// alarm can't change the current one.
  int _run = 0;

  AlarmPhase get phase => _phase;
  AlarmKind get kind => _kind;
  bool get isDemo => _demo;
  int get secondsLeft => _secondsLeft;
  bool get locationFound => _locationFound;
  bool get active => _phase != AlarmPhase.idle;
  String? get alertId => _alertId;
  bool get retrying => _retryTimer?.isActive ?? false;

  List<ContactDelivery> get deliveries => List.unmodifiable(_deliveries);
  int get total => _deliveries.length;
  int get reached =>
      _deliveries.where((d) => d.state == DeliveryState.sent).length;

  // ---------- Triggers ----------

  void onBandEvent(BandEvent event) {
    final age = Duration(seconds: event.ageSeconds);
    switch (event.type) {
      case BandEventType.none:
        break;
      case BandEventType.fallDetected:
        _startCountdown(elapsed: age);
      case BandEventType.fallConfirmed:
        // Normally the phone's own countdown ends first. This covers a phone
        // that connected late or missed the start.
        if (_phase == AlarmPhase.countdown && !_demo) {
          _send(_kind, age: age);
        } else if (_phase == AlarmPhase.idle || _demo) {
          log.add('Band: fall not cancelled', important: true);
          _send(AlarmKind.fall, age: age);
        }
      case BandEventType.sos:
        log.add('Band: SOS button held', important: true);
        _raiseSos(age: age);
      case BandEventType.cancelled:
        if (!active) return;
        log.add('Band: alarm cancelled by the wearer');
        _cancel(tellBand: false);
    }
  }

  /// The SOS button in the app.
  void sos() {
    log.add('SOS pressed on the phone', important: true);
    _raiseSos();
  }

  void _raiseSos({Duration age = Duration.zero}) {
    // While an SOS is going out, a second one adds nothing. During a fall
    // countdown it means "don't wait".
    if (_phase == AlarmPhase.sending && !_demo) return;
    _send(AlarmKind.sos, age: age);
  }

  /// Shows the whole flow without contacting anyone.
  void startDemo() {
    if (active) return;
    log.add('Demo: simulated fall, nothing will be sent');
    _startCountdown(demo: true);
  }

  // ---------- Countdown ----------

  void _startCountdown({bool demo = false, Duration elapsed = Duration.zero}) {
    // A real fall replaces a demo and a finished alarm, never a live one.
    final busy = _phase == AlarmPhase.countdown || _phase == AlarmPhase.sending;
    if (busy && !_demo) return;

    _reset();
    _demo = demo;
    _kind = AlarmKind.fall;
    _phase = AlarmPhase.countdown;
    _secondsLeft = (countdownSeconds - elapsed.inSeconds)
        .clamp(1, countdownSeconds)
        .toInt();
    if (!demo) {
      log.add('Possible fall: $_secondsLeft s for the wearer to cancel',
          important: true);
      _location = phone.locate();
    }
    phone.startAlarm(
      demo ? 'Demo: fall detected' : 'Fall detected',
      'Open StepSecure to cancel if you are OK',
    );
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      _secondsLeft--;
      if (_secondsLeft <= 0) {
        _send(AlarmKind.fall, demo: demo);
      } else {
        notifyListeners();
      }
    });
    notifyListeners();
  }

  // ---------- Sending ----------

  Future<void> _send(
    AlarmKind kind, {
    Duration age = Duration.zero,
    bool demo = false,
  }) async {
    final pendingLocation = _location;
    _reset();
    final run = _run;
    _demo = demo;
    _kind = kind;
    _phase = AlarmPhase.sending;
    _deliveries = store.contacts.map(ContactDelivery.new).toList();
    notifyListeners();

    if (_demo) {
      await Future<void>.delayed(const Duration(seconds: 2));
      if (run != _run) return;
      _phase = AlarmPhase.sent;
      await phone.stopAlarm();
      log.add('Demo finished: nothing was sent');
      notifyListeners();
      return;
    }

    if (kind == AlarmKind.sos) {
      unawaited(phone.startAlarm('SOS', 'Alerting your contacts'));
    }
    final now = _clock();
    _alertId = '${now.millisecondsSinceEpoch.toRadixString(36)}-${kind.code}';
    reporter.alertRaised(_alertId!, kind, now.subtract(age));

    final location = await (pendingLocation ?? phone.locate());
    if (run != _run) return;
    _locationFound = location != null;
    if (location == null) log.add('Location not available');

    final text = AlertMessages.alert(kind, store.wearerName,
        location: location, age: age, now: now);
    await _sendRound(run, text);
    if (run != _run) return;

    _finishRound();
    unawaited(phone.stopAlarm());
    if (reached > 0) {
      unawaited(sendToBand(BandCommand.helpNotified));
    }
    if (store.callFirstContact && _deliveries.isNotEmpty) {
      final first = _deliveries.first.contact;
      final started = await phone.call(first.phone);
      log.add(started
          ? 'Calling ${first.name}'
          : "Couldn't start a call to ${first.name}");
    }
    _scheduleRetry(run, text, 0);
  }

  Future<void> _sendRound(int run, String text) async {
    for (final d in _deliveries) {
      if (d.state == DeliveryState.sent) continue;
      final ok = await phone.sendSms(d.contact.phone, text);
      if (run != _run) {
        // Cancelled while this message was on its way. It still arrived, so
        // this person must hear that it was a false alarm.
        if (ok) _lateDelivery(d.contact);
        return;
      }
      d.state = ok ? DeliveryState.sent : DeliveryState.failed;
      log.add(ok
          ? 'SMS sent to ${d.contact.name}'
          : 'SMS to ${d.contact.name} failed');
      notifyListeners();
    }
  }

  void _finishRound() {
    _phase = AlarmPhase.sent;
    if (total == 0) {
      log.add('No emergency contacts: no SMS was sent', important: true);
    } else {
      log.add('Alert sent to $reached of $total contacts', important: true);
    }
    reporter.smsFinished(_alertId!, reached, total);
    notifyListeners();
  }

  void _scheduleRetry(int run, String text, int attempt) {
    if (run != _run || reached == total || attempt >= retryDelays.length) {
      return;
    }
    _retryTimer = Timer(retryDelays[attempt], () async {
      if (run != _run) return;
      log.add('Trying the failed messages again');
      await _sendRound(run, text);
      if (run != _run) return;
      _finishRound();
      _scheduleRetry(run, text, attempt + 1);
      notifyListeners();
    });
    notifyListeners();
  }

  // ---------- Ending ----------

  /// "I'm OK" on the phone.
  void cancelFromPhone() {
    if (!active) return;
    log.add('Alarm cancelled on the phone');
    _cancel(tellBand: true);
  }

  void _cancel({required bool tellBand}) {
    final demo = _demo;
    final afterSending =
        _phase == AlarmPhase.sending || _phase == AlarmPhase.sent;
    final told = _deliveries
        .where((d) => d.state == DeliveryState.sent)
        .map((d) => d.contact)
        .toList();
    final id = _alertId;

    phone.stopAlarm();
    if (tellBand) sendToBand(BandCommand.stopAlarm);
    _reset();
    notifyListeners();

    if (demo || !afterSending) return;
    if (id != null) reporter.alertCancelled(id);
    if (told.isNotEmpty) _sendAllClear(told);
  }

  Future<void> _sendAllClear(List<EmergencyContact> people) async {
    if (!store.sendFalseAlarmSms) return;
    final text = AlertMessages.falseAlarm(store.wearerName);
    var ok = 0;
    for (final person in people) {
      if (await phone.sendSms(person.phone, text)) ok++;
    }
    log.add('False alarm SMS sent to $ok of ${people.length} contacts');
  }

  void _lateDelivery(EmergencyContact contact) {
    log.add('SMS to ${contact.name} went out before the cancel');
    _sendAllClear([contact]);
  }

  /// Closes the screen. The alert stays active for the people who got it.
  void close() {
    if (_phase != AlarmPhase.sent) return;
    sendToBand(BandCommand.stopAlarm);
    _reset();
    notifyListeners();
  }

  void _reset() {
    _run++;
    _timer?.cancel();
    _retryTimer?.cancel();
    _timer = null;
    _retryTimer = null;
    _location = null;
    _phase = AlarmPhase.idle;
    _demo = false;
    _deliveries = [];
    _locationFound = false;
    _alertId = null;
    _secondsLeft = 0;
  }

  @override
  void dispose() {
    _reset();
    super.dispose();
  }
}
