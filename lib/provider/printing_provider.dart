import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_pos_printer_platform_image_3/flutter_pos_printer_platform_image_3.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:esc_pos_utils_plus/esc_pos_utils_plus.dart';
import 'package:dio/dio.dart';

enum PrinterRole { receipt, label }
enum PrinterConnectionType { bluetooth, usb }

class PrintingProvider with ChangeNotifier {
  final printerManager = PrinterManager.instance;
  final List<BluetoothPrinter> _bluetoothDevices = [];
  final List<UsbPrinter> _usbDevices = [];
  
  bool _isScanning = false;
  
  // Receipt printer state
  PrinterConnectionType _receiptConnectionType = PrinterConnectionType.bluetooth;
  int _receiptPaperWidthMm = 80;
  bool _receiptIsConnected = false;
  BluetoothPrinter? _selectedReceiptBluetoothPrinter;
  UsbPrinter? _selectedReceiptUsbPrinter;

  // Label printer state
  PrinterConnectionType _labelConnectionType = PrinterConnectionType.bluetooth;
  int _labelPaperWidthMm = 80;
  bool _labelIsConnected = false;
  BluetoothPrinter? _selectedLabelBluetoothPrinter;
  UsbPrinter? _selectedLabelUsbPrinter;
  
  bool _autoPrint = false;

  Uint8List? _logoBytes;
  String? _cachedLogoPath;
  Uint8List? get logoBytes => _logoBytes;
  
  List<BluetoothPrinter> get bluetoothDevices => _bluetoothDevices;
  List<UsbPrinter> get usbDevices => _usbDevices;
  bool get isScanning => _isScanning;
  
  // Backwards compatibility getters
  bool get isConnected => _receiptIsConnected;
  int get paperWidthMm => _receiptPaperWidthMm;
  PaperSize get paperSize => paperSizeForRole(PrinterRole.receipt);
  
  PrinterConnectionType get connectionType => _receiptConnectionType;
  BluetoothPrinter? get selectedBluetoothPrinter => _selectedReceiptBluetoothPrinter;
  UsbPrinter? get selectedUsbPrinter => _selectedReceiptUsbPrinter;

  // Role-specific getters
  PrinterConnectionType connectionTypeForRole(PrinterRole role) => 
      role == PrinterRole.receipt ? _receiptConnectionType : _labelConnectionType;

  bool isConnectedForRole(PrinterRole role) => 
      role == PrinterRole.receipt ? _receiptIsConnected : _labelIsConnected;

  int paperWidthMmForRole(PrinterRole role) => 
      role == PrinterRole.receipt ? _receiptPaperWidthMm : _labelPaperWidthMm;

  PaperSize paperSizeForRole(PrinterRole role) {
    final width = paperWidthMmForRole(role);
    if (width <= 58) return PaperSize.mm58;
    if (width <= 72) return PaperSize.mm72;
    return PaperSize.mm80;
  }

  bool get autoPrint => _autoPrint;

  PrintingProvider() {
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    
    final receiptTypeIndex = prefs.getInt('printer_type_receipt') ?? prefs.getInt('printer_type') ?? 0;
    _receiptConnectionType = PrinterConnectionType.values[receiptTypeIndex];
    _receiptPaperWidthMm = prefs.getInt('paper_width_mm_receipt') ?? prefs.getInt('paper_width_mm') ?? 80;

    final labelTypeIndex = prefs.getInt('printer_type_label') ?? 0;
    _labelConnectionType = PrinterConnectionType.values[labelTypeIndex];
    _labelPaperWidthMm = prefs.getInt('paper_width_mm_label') ?? 80;
    
    _autoPrint = prefs.getBool('auto_print') ?? false;
    
    notifyListeners();
  }

  void setAutoPrint(bool value) {
    _autoPrint = value;
    SharedPreferences.getInstance().then((prefs) {
      prefs.setBool('auto_print', value);
    });
    notifyListeners();
  }

  void setPaperWidth(PrinterRole role, int widthMm) {
    if (role == PrinterRole.receipt) {
      _receiptPaperWidthMm = widthMm;
      SharedPreferences.getInstance().then((prefs) {
        prefs.setInt('paper_width_mm_receipt', widthMm);
      });
    } else {
      _labelPaperWidthMm = widthMm;
      SharedPreferences.getInstance().then((prefs) {
        prefs.setInt('paper_width_mm_label', widthMm);
      });
    }
    notifyListeners();
  }

  Future<void> fetchAndCacheLogo(String? url) async {
    if (url == null || url.isEmpty) {
      if (_logoBytes != null || _cachedLogoPath != null) {
        _logoBytes = null;
        _cachedLogoPath = null;
        notifyListeners();
      }
      return;
    }

    if (_logoBytes != null && _cachedLogoPath == url) return;

    try {
      final file = File(url);
      if (await file.exists()) {
        _logoBytes = await file.readAsBytes();
        _cachedLogoPath = url;
        notifyListeners();
        return;
      }
      if (url.startsWith('http')) {
        final response = await Dio().get<List<int>>(
          url,
          options: Options(responseType: ResponseType.bytes),
        );
        if (response.data != null) {
          _logoBytes = Uint8List.fromList(response.data!);
          _cachedLogoPath = url;
          debugPrint('Logo fetched and cached successfully: $url');
          notifyListeners();
        }
      }
    } catch (e) {
      debugPrint('Error fetching logo: $e');
    }
  }

  void setPaperSize(PaperSize size) {
    if (size == PaperSize.mm58) setPaperWidth(PrinterRole.receipt, 58);
    if (size == PaperSize.mm72) setPaperWidth(PrinterRole.receipt, 72);
    if (size == PaperSize.mm80) setPaperWidth(PrinterRole.receipt, 80);
  }

  void setConnectionType(PrinterRole role, PrinterConnectionType type) {
    if (role == PrinterRole.receipt) {
      _receiptConnectionType = type;
      _selectedReceiptBluetoothPrinter = null;
      _selectedReceiptUsbPrinter = null;
      _receiptIsConnected = false;
      SharedPreferences.getInstance().then((prefs) {
        prefs.setInt('printer_type_receipt', type.index);
      });
    } else {
      _labelConnectionType = type;
      _selectedLabelBluetoothPrinter = null;
      _selectedLabelUsbPrinter = null;
      _labelIsConnected = false;
      SharedPreferences.getInstance().then((prefs) {
        prefs.setInt('printer_type_label', type.index);
      });
    }
    notifyListeners();
  }

  Future<void> scanDevices(PrinterRole role) async {
    _isScanning = true;
    _bluetoothDevices.clear();
    _usbDevices.clear();
    notifyListeners();

    final type = connectionTypeForRole(role);
    try {
      if (type == PrinterConnectionType.bluetooth) {
        printerManager.discovery(type: PrinterType.bluetooth).listen((device) {
          if (!_bluetoothDevices.any((d) => d.address == device.address)) {
            _bluetoothDevices.add(BluetoothPrinter(
              deviceName: device.name,
              address: device.address,
              type: PrinterType.bluetooth,
            ));
            notifyListeners();
          }
        });
      } else {
        printerManager.discovery(type: PrinterType.usb).listen((device) {
          if (!_usbDevices.any((d) => d.vendorId == device.vendorId && d.productId == device.productId)) {
            _usbDevices.add(UsbPrinter(
              deviceName: device.name,
              vendorId: device.vendorId,
              productId: device.productId,
              type: PrinterType.usb,
            ));
            notifyListeners();
          }
        });
      }
    } catch (e) {
      debugPrint("Scan error: $e");
    }

    Future.delayed(const Duration(seconds: 10), () {
      _isScanning = false;
      notifyListeners();
    });
  }

  dynamic selectedPrinter(PrinterRole role) {
    if (role == PrinterRole.receipt) {
      return _receiptConnectionType == PrinterConnectionType.bluetooth 
          ? _selectedReceiptBluetoothPrinter 
          : _selectedReceiptUsbPrinter;
    } else {
      return _labelConnectionType == PrinterConnectionType.bluetooth 
          ? _selectedLabelBluetoothPrinter 
          : _selectedLabelUsbPrinter;
    }
  }

  Future<bool> connect(PrinterRole role, dynamic device) async {
    try {
      if (device is BluetoothPrinter) {
        if (role == PrinterRole.receipt) {
          _selectedReceiptBluetoothPrinter = device;
        } else {
          _selectedLabelBluetoothPrinter = device;
        }
        final model = BluetoothPrinterInput(
          name: device.deviceName ?? '',
          address: device.address ?? '',
          isBle: false,
        );
        await printerManager.connect(type: PrinterType.bluetooth, model: model);
      } else if (device is UsbPrinter) {
        if (role == PrinterRole.receipt) {
          _selectedReceiptUsbPrinter = device;
        } else {
          _selectedLabelUsbPrinter = device;
        }
        final model = UsbPrinterInput(
          name: device.deviceName ?? '',
          vendorId: device.vendorId,
          productId: device.productId,
        );
        await printerManager.connect(type: PrinterType.usb, model: model);
      }
      
      if (role == PrinterRole.receipt) {
        _receiptIsConnected = true;
      } else {
        _labelIsConnected = true;
      }
      notifyListeners();
      return true;
    } catch (e) {
      if (role == PrinterRole.receipt) {
        _receiptIsConnected = false;
      } else {
        _labelIsConnected = false;
      }
      notifyListeners();
      return false;
    }
  }

  Future<void> disconnect(PrinterRole role) async {
    final type = connectionTypeForRole(role) == PrinterConnectionType.bluetooth 
        ? PrinterType.bluetooth 
        : PrinterType.usb;
    await printerManager.disconnect(type: type);
    if (role == PrinterRole.receipt) {
      _receiptIsConnected = false;
    } else {
      _labelIsConnected = false;
    }
    notifyListeners();
  }

  Future<void> testPrint(PrinterRole role) async {
    if (!isConnectedForRole(role)) return;

    final profile = await CapabilityProfile.load();
    final generator = Generator(paperSizeForRole(role), profile);
    List<int> bytes = [];

    final width = paperWidthMmForRole(role);
    final connType = connectionTypeForRole(role);

    bytes += generator.text('${role == PrinterRole.receipt ? 'RECEIPT' : 'LABEL'} PRINTER TEST',
        styles: PosStyles(
          align: PosAlign.center, 
          bold: true, 
          height: width < 44 ? PosTextSize.size1 : PosTextSize.size2, 
          width: width < 44 ? PosTextSize.size1 : PosTextSize.size2
        ));
    bytes += generator.feed(1);
    bytes += generator.text('Width: ${width}mm', styles: const PosStyles(align: PosAlign.center));
    bytes += generator.text('Connection: ${connType.name.toUpperCase()}', styles: const PosStyles(align: PosAlign.center));
    bytes += generator.text('Date: ${DateTime.now().toString().substring(0, 19)}', styles: const PosStyles(align: PosAlign.center));
    bytes += generator.feed(2);
    bytes += generator.cut();

    final type = connType == PrinterConnectionType.bluetooth 
        ? PrinterType.bluetooth 
        : PrinterType.usb;
        
    await printerManager.send(type: type, bytes: bytes);
  }
}

class BluetoothPrinter {
  final String? deviceName;
  final String? address;
  final PrinterType type;

  BluetoothPrinter({this.deviceName, this.address, required this.type});
}

class UsbPrinter {
  final String? deviceName;
  final String? vendorId;
  final String? productId;
  final PrinterType type;

  UsbPrinter({this.deviceName, this.vendorId, this.productId, required this.type});
  
  String get address => '$vendorId:$productId';
}
