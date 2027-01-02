{ Migracoes que o MultiProject aceita executar: nome e SHA-256 com fim de linha LF.
  Gerado por tools/gen_migrations_list.py; rode de novo ao criar uma migracao. }
const
  PJ_MIGRATIONS: array[0..9] of record Name, Hash: string; end = (
    (Name: '001_organizations.sql'; Hash: '9fb10b17986e686136a436bc940405aa363e65d141a6664ff4008b70d52cb52c'),
    (Name: '002_projects.sql'; Hash: '197e4ec80a3bba87575395a415b15cdd9a5e0d21cfc8386a92c6cde8273691ec'),
    (Name: '003_tasks.sql'; Hash: 'fa3c9074037de51880741375df27b7bd7e41a9645c0aad9517199193dcbb76b7'),
    (Name: '004_dependencies.sql'; Hash: '0ab490869bf3db43dd39d6922692473626d26f60d8261f396b13193479c69c9e'),
    (Name: '005_resources.sql'; Hash: 'a0f7ab22e8edf8c66557f06826ac4e4a376718115477e765906e49200a062dd6'),
    (Name: '006_assignments.sql'; Hash: 'd5971b62fe258b4b58166656b7dc43872f00b8f82e25ee6a12f7b1743f1f1d51'),
    (Name: '007_approval_tables.sql'; Hash: 'a7af5e59370c63b201bcee7ea37bfd96a29058e50ca61db83f668aea4c3a4a68'),
    (Name: '008_approval_functions.sql'; Hash: 'da873d068305508783a0255de6599b1ce04b1c75557f5cf2119ff3a532032925'),
    (Name: '009_owner_people_open.sql'; Hash: 'da9748f759faeb9e2a8168d7545572038037c79f5a462579cfb4514788122098'),
    (Name: '010_admin_people.sql'; Hash: 'da4ae72fee61c07ef5b379f7019eb9e3e183ca6b04091ea9ae6bf050537bc677'));
