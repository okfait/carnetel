# NoteInCatalog

Catalog școlar simplu care merge pe telefon (îl pui pe ecranul de pornire).

- Datele (clase, elevi, note…) **nu sunt în cod**: stau în baza de date Supabase și se adaugă din aplicație, în modul profesor.
- Modul elev/părinte: doar vede notele, absențele, orarul, temele și poate trimite mesaje.
- Modul profesor: intri cu un PIN și poți schimba tot.
- `setup.sql` creează baza de date (se rulează o singură dată în Supabase → SQL Editor).
