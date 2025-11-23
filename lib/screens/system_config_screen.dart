// lib/screens/system_config_screen.dart - CON SELEZIONE PDF
import 'package:flutter/material.dart';
import 'dart:io' show File, Platform;
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:jamset_new/main.dart' as app_main;

class SystemConfigScreen extends StatefulWidget {
  const SystemConfigScreen({super.key});

  @override
  State<SystemConfigScreen> createState() => _SystemConfigScreenState();
}

class _SystemConfigScreenState extends State<SystemConfigScreen> {
  Map<String, dynamic> currentConfig = {};
  Map<int, CatalogInfo> catalogs = {};
  bool isLoading = true;
  String databasePath = '';

  @override
  void initState() {
    super.initState();
    _loadCurrentConfig();
  }

  Future<void> _loadCurrentConfig() async {
    setState(() => isLoading = true);

    try {
      // 1. Carica configurazione di sistema
      await _loadSystemConfig();

      // 2. Verifica stato cataloghi
      await _checkCatalogsStatus();

    } catch (e) {
      print("Errore caricamento configurazione: $e");
    } finally {
      setState(() => isLoading = false);
    }
  }

  Future<void> _loadSystemConfig() async {
    final db = app_main.dbGlobale;
    if (db == null) throw Exception("Database globale non disponibile");

    // Salva il percorso database
    databasePath = app_main.gDatabasePath;

    // Leggi configurazione da DatiSistremaApp
    final configData = await db.query('DatiSistremaApp', limit: 1);
    if (configData.isNotEmpty) {
      currentConfig = {
        'sistemaOperativo': Platform.operatingSystem,
        'tipoInterfaccia': _getInterfaceType(),
        'percorsoPdf': configData.first['PercorsoPdf'] ?? 'Non impostato',
        'idCatalogoAttivo': configData.first['id_catalogo_attivo'] ?? 1,
      };
    }

    // Leggi elenco cataloghi
    final catalogData = await db.rawQuery('SELECT * FROM elenco_cataloghi');
    for (var catalog in catalogData) {
      catalogs[catalog['id'] as int] = CatalogInfo(
        name: catalog['nome_file_db'] as String,
        id: catalog['id'] as int,
      );
    }
  }

  Future<void> _checkCatalogsStatus() async {
    final dbPath = app_main.gDatabasePath;

    for (var catalog in catalogs.values) {
      final dbFile = File(join(dbPath, catalog.name));
      final exists = await dbFile.exists();

      if (exists) {
        try {
          // Conta record se il database esiste
          final db = await openDatabase(join(dbPath, catalog.name));
          final countResult = await db.rawQuery('SELECT COUNT(*) as count FROM spartiti');
          catalog.recordCount = countResult.first['count'] as int;
          catalog.exists = true;
          await db.close();
        } catch (e) {
          catalog.exists = true;
          catalog.recordCount = -1; // Errore nel conteggio
        }
      } else {
        catalog.exists = false;
        catalog.recordCount = 0;
      }
    }
  }

  String _getInterfaceType() {
    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      return 'Desktop';
    } else if (Platform.isAndroid || Platform.isIOS) {
      return 'Mobile';
    }
    return 'Web';
  }

  Future<void> _createNuovoDb(BuildContext context, String nomeFileDb) async {
    try {
      setState(() => isLoading = true);

      final dbPath = app_main.gDatabasePath;
      final nuovoDb = File(join(dbPath, nomeFileDb));

      // Verifica se esiste già
      if (await nuovoDb.exists()) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$nomeFileDb esiste già!')),
        );
        return;
      }

      // Crea il database
      final db = await openDatabase(join(dbPath, nomeFileDb));

      // Copia la struttura da VecchioDb.db (senza dati esempio)
      await _copyDatabaseStructure(db, nomeFileDb);
      await db.close();

      // Ricarica lo stato
      await _loadCurrentConfig();

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('$nomeFileDb creato con successo!'),
          backgroundColor: Colors.green,
        ),
      );

    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Errore creazione database $nomeFileDb: $e'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      setState(() => isLoading = false);
    }
  }

  Future<void> _copyDatabaseStructure(Database targetDb, String dbName) async {
    // Crea la tabella spartiti con la stessa struttura di VecchioDb.db
    await targetDb.execute('''
      CREATE TABLE spartiti (
        IdBra INTEGER PRIMARY KEY AUTOINCREMENT,
        titolo TEXT,
        autore TEXT,
        volume TEXT,
        ArchivioProvenienza TEXT,
        strumento TEXT,
        percResto TEXT,
        created_at INTEGER DEFAULT (strftime('%s', 'now')),
        updated_at INTEGER DEFAULT (strftime('%s', 'now'))
      )
    ''');

    // Crea l'indice FTS se siamo su Windows
    if (Platform.isWindows) {
      await targetDb.execute('''
        CREATE VIRTUAL TABLE spartiti_fts USING fts5 (
          titolo, autore, volume, ArchivioProvenienza, strumento,
          content = 'spartiti', content_rowid = 'IdBra'
        )
      ''');

      // Trigger per FTS
      await targetDb.execute('''
        CREATE TRIGGER spartiti_ai AFTER INSERT ON spartiti BEGIN
          INSERT INTO spartiti_fts(rowid, titolo, autore, volume, ArchivioProvenienza, strumento)
          VALUES (new.IdBra, new.titolo, new.autore, new.volume, new.ArchivioProvenienza, new.strumento);
        END;
      ''');

      await targetDb.execute('''
        CREATE TRIGGER spartiti_ad AFTER DELETE ON spartiti BEGIN
          INSERT INTO spartiti_fts(spartiti_fts, rowid, titolo, autore, volume, ArchivioProvenienza, strumento) 
          VALUES('delete', old.IdBra, old.titolo, old.autore, old.volume, old.ArchivioProvenienza, old.strumento);
        END;
      ''');

      await targetDb.execute('''
        CREATE TRIGGER spartiti_au AFTER UPDATE ON spartiti BEGIN
          INSERT INTO spartiti_fts(spartiti_fts, rowid, titolo, autore, volume, ArchivioProvenienza, strumento) 
          VALUES('delete', old.IdBra, old.titolo, old.autore, old.volume, old.ArchivioProvenienza, old.strumento);
          INSERT INTO spartiti_fts(rowid, titolo, autore, volume, ArchivioProvenienza, strumento)
          VALUES (new.IdBra, new.titolo, new.autore, new.volume, new.ArchivioProvenienza, new.strumento);
        END;
      ''');
    }

    print("Struttura database $dbName creata con successo!");
  }

  // === METODI GESTIONE CATALOGHI ===

  Future<void> _aggiungiCatalogo(BuildContext context) async {
    final nomeController = TextEditingController();

    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Aggiungi Nuovo Catalogo'),
        content: TextField(
          controller: nomeController,
          decoration: const InputDecoration(
            labelText: 'Nome catalogo',
            hintText: 'es. ClassicalMusic.db',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Annulla'),
          ),
          ElevatedButton(
            onPressed: () {
              if (nomeController.text.isNotEmpty) {
                Navigator.pop(context, nomeController.text);
              }
            },
            child: const Text('Crea'),
          ),
        ],
      ),
    );

    if (result != null && result.isNotEmpty) {
      await _creaENuovoCatalogo(context, result);
    }
  }

  Future<void> _creaENuovoCatalogo(BuildContext context, String nomeCatalogo) async {
    try {
      setState(() => isLoading = true);

      // Assicurati che abbia estensione .db
      String nomeFile = nomeCatalogo.endsWith('.db') ? nomeCatalogo : '$nomeCatalogo.db';

      // Crea il database
      await _createNuovoDb(context, nomeFile);

      // Aggiungi a elenco_cataloghi
      final dbGlobale = app_main.dbGlobale;
      if (dbGlobale != null) {
        // Trova il prossimo ID disponibile
        final maxIdResult = await dbGlobale.rawQuery(
            'SELECT MAX(id) as max_id FROM elenco_cataloghi'
        );
        final nextId = (maxIdResult.first['max_id'] as int? ?? 0) + 1;

        await dbGlobale.insert('elenco_cataloghi', {
          'id': nextId,
          'nome_file_db': nomeFile,
        });

        // Ricarica i dati
        await _loadCurrentConfig();

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Catalogo $nomeFile aggiunto con successo!'),
            backgroundColor: Colors.green,
          ),
        );
      }

    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Errore aggiunta catalogo: $e'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      setState(() => isLoading = false);
    }
  }

  Future<void> _cambiaCatalogoAttivo(BuildContext context, int nuovoIdCatalogo) async {
    try {
      setState(() => isLoading = true);

      final dbGlobale = app_main.dbGlobale;
      if (dbGlobale != null) {
        await dbGlobale.update(
          'DatiSistremaApp',
          {'id_catalogo_attivo': nuovoIdCatalogo},
        );

        // Ricarica configurazione
        await _loadCurrentConfig();

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Catalogo attivo cambiato!'),
            backgroundColor: Colors.green,
          ),
        );
      }

    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Errore cambio catalogo: $e'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      setState(() => isLoading = false);
    }
  }

  Future<void> _rimuoviCatalogo(BuildContext context, CatalogInfo catalogo) async {
    // Non permettere di rimuovere il catalogo attivo
    final catalogoAttivo = currentConfig['idCatalogoAttivo'] as int? ?? 1;
    if (catalogo.id == catalogoAttivo) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Non puoi rimuovere il catalogo attivo!'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    final conferma = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Conferma Rimozione'),
        content: Text('Vuoi rimuovere il catalogo "${catalogo.name}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annulla'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Rimuovi'),
          ),
        ],
      ),
    );

    if (conferma == true) {
      try {
        setState(() => isLoading = true);

        final dbGlobale = app_main.dbGlobale;
        if (dbGlobale != null) {
          await dbGlobale.delete(
            'elenco_cataloghi',
            where: 'id = ?',
            whereArgs: [catalogo.id],
          );

          // Ricarica i dati
          await _loadCurrentConfig();

          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Catalogo ${catalogo.name} rimosso!'),
              backgroundColor: Colors.green,
            ),
          );
        }

      } catch (e) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Errore rimozione catalogo: $e'),
            backgroundColor: Colors.red,
          ),
        );
      } finally {
        setState(() => isLoading = false);
      }
    }
  }

  // === METODI PER SELEZIONE PERCORSO PDF ===

  Future<void> _selezionaPercorsoPdf(BuildContext context) async {
    try {
      String? selectedDirectory = await FilePicker.platform.getDirectoryPath(
        dialogTitle: 'Seleziona la cartella dei file PDF',
      );

      if (selectedDirectory != null) {
        await _salvaPercorsoPdf(selectedDirectory);

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Percorso PDF salvato: $selectedDirectory'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Errore selezione percorso: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _salvaPercorsoPdf(String percorso) async {
    final dbGlobale = app_main.dbGlobale;
    if (dbGlobale != null) {
      await dbGlobale.update(
        'DatiSistremaApp',
        {'PercorsoPdf': percorso},
      );

      // Aggiorna anche la variabile globale
      app_main.gPercorsoPdf = percorso;

      // Ricarica la configurazione
      await _loadCurrentConfig();
    }
  }

  Future<void> _usaPercorsoPredefinito(BuildContext context) async {
    try {
      String defaultPath;

      if (Platform.isWindows) {
        defaultPath = r'C:\Spartiti';
      } else if (Platform.isAndroid) {
        final directory = await getExternalStorageDirectory();
        defaultPath = '${directory?.path}/Spartiti';
      } else {
        final directory = await getApplicationDocumentsDirectory();
        defaultPath = '${directory.path}/Spartiti';
      }

      await _salvaPercorsoPdf(defaultPath);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Percorso predefinito impostato: $defaultPath'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Errore percorso predefinito: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Configurazione Sistema'),
            if (databasePath.isNotEmpty)
              Text(
                'Percorso DB: ${_shortenPath(databasePath)}',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.normal,
                ),
              ),
          ],
        ),
        backgroundColor: Colors.blueGrey[700],
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : _buildConfigView(context),
    );
  }

  String _shortenPath(String path) {
    // Accorcia il percorso per renderlo più leggibile
    if (path.length > 50) {
      final segments = path.split(Platform.pathSeparator);
      if (segments.length > 3) {
        return '...${Platform.pathSeparator}${segments.sublist(segments.length - 3).join(Platform.pathSeparator)}';
      }
    }
    return path;
  }

  Widget _buildConfigView(BuildContext context) {
    final activeCatalogId = currentConfig['idCatalogoAttivo'] as int? ?? 1;
    final activeCatalog = catalogs[activeCatalogId];

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // SEZIONE CONFIGURAZIONE
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.settings, color: Colors.blue),
                      SizedBox(width: 8),
                      Text('CONFIGURAZIONE ATTUALE',
                          style: TextStyle(fontWeight: FontWeight.bold)),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _buildConfigItem('Sistema Operativo',
                      currentConfig['sistemaOperativo']?.toString() ?? 'N/D'),
                  _buildConfigItem('Tipo Interfaccia',
                      currentConfig['tipoInterfaccia']?.toString() ?? 'N/D'),
                  Row(
                    children: [
                      Expanded(
                        child: _buildConfigItem('Percorso PDF',
                            currentConfig['percorsoPdf']?.toString() ?? 'Non impostato'),
                      ),
                      IconButton(
                        icon: const Icon(Icons.folder_open, color: Colors.blue),
                        onPressed: () => _selezionaPercorsoPdf(context),
                        tooltip: 'Seleziona cartella PDF',
                      ),
                    ],
                  ),
                  _buildConfigItem('Catalogo Attivo',
                      '${activeCatalog?.name ?? "N/D"} ${activeCatalog?.exists == true ? "✅" : "❌"}'),
                  _buildConfigItem('Percorso Database', databasePath),
                ],
              ),
            ),
          ),

          const SizedBox(height: 20),

          // SEZIONE CATALOGHI
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.storage, color: Colors.green),
                      SizedBox(width: 8),
                      Text('CATALOGHI DATABASE',
                          style: TextStyle(fontWeight: FontWeight.bold)),
                    ],
                  ),
                  const SizedBox(height: 16),
                  ...catalogs.values.map((catalog) => _buildCatalogItem(catalog, context)),
                ],
              ),
            ),
          ),

          const SizedBox(height: 20),

          // PULSANTI AZIONE
          Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: isLoading ? null : () => _aggiungiCatalogo(context),
                      icon: const Icon(Icons.add),
                      label: const Text('Nuovo Catalogo'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: isLoading ? null : _loadCurrentConfig,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Aggiorna'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ElevatedButton.icon(
                onPressed: isLoading ? null : () => _createNuovoDb(context, 'JazzStandards.db'),
                icon: const Icon(Icons.library_music),
                label: const Text('Crea JazzStandards.db'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.orange,
                  foregroundColor: Colors.white,
                ),
              ),
              const SizedBox(height: 10),
              ElevatedButton.icon(
                onPressed: isLoading ? null : () => _usaPercorsoPredefinito(context),
                icon: const Icon(Icons.folder_special),
                label: const Text('Percorso PDF Predefinito'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.purple,
                  foregroundColor: Colors.white,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildConfigItem(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        children: [
          Text('● $label: ',
              style: const TextStyle(fontWeight: FontWeight.w500)),
          Expanded(
            child: SelectableText(
              value,
              style: const TextStyle(fontFamily: 'Monospace'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCatalogItem(CatalogInfo catalog, BuildContext context) {
    final isAttivo = catalog.id == (currentConfig['idCatalogoAttivo'] as int? ?? 1);
    String recordText;

    if (!catalog.exists) {
      recordText = '(DA CREARE)';
    } else if (catalog.recordCount == -1) {
      recordText = '(ERRORE CONTEggio)';
    } else {
      recordText = '(${catalog.recordCount} record)';
    }

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4.0),
      child: ListTile(
        leading: Icon(
          isAttivo ? Icons.star : Icons.folder,
          color: isAttivo ? Colors.amber : Colors.blue,
        ),
        title: Text('${catalog.id} - ${catalog.name}'),
        subtitle: Text(recordText),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!isAttivo) ...[
              IconButton(
                icon: const Icon(Icons.star_border, size: 20),
                onPressed: () => _cambiaCatalogoAttivo(context, catalog.id),
                tooltip: 'Imposta come attivo',
              ),
              IconButton(
                icon: const Icon(Icons.delete, size: 20, color: Colors.red),
                onPressed: () => _rimuoviCatalogo(context, catalog),
                tooltip: 'Rimuovi catalogo',
              ),
            ],
            if (isAttivo)
              const Icon(Icons.check_circle, color: Colors.green, size: 20),
          ],
        ),
      ),
    );
  }
}

class CatalogInfo {
  final String name;
  final int id;
  bool exists;
  int recordCount;

  CatalogInfo({
    required this.name,
    required this.id,
    this.exists = false,
    this.recordCount = 0,
  });
}

