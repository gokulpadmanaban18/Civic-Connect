# Location data

**Included:** the 38 districts (English and Tamil names). **Not included:** taluks, villages, towns,
localities. Nothing has been invented, so those lists are empty until you import them.

## Source
Local Government Directory (Ministry of Panchayati Raj): https://lgdirectory.gov.in/downloadDirectory.do
Also published on https://www.data.gov.in/catalog/local-government-directory-lgd
Check the licence shown for the file you download and credit the source in the app.

## Import
1. Download Tamil Nadu sub-districts, villages and urban local bodies.
2. Reshape into `taluks.csv` and `places.csv` (headers are listed at the top of
   `database/import/import_locations.sql`) and save them in `database/import/`.
3. Run the command at the top of that file.

The importer has only been tested with fake rows, not a real LGD file. LGD column names will differ,
and its sub-districts should be checked against the current revenue taluk list.
Street-level localities are generally not in LGD; users type the exact locality and pin it on the map.
Rows removed upstream are not deactivated automatically.
Tamil district spellings should be reviewed by a Tamil reader.
