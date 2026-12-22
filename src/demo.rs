use super::*;
pub fn populate(db: &Connection, now: i64) -> Result<()> {
    for d in ["Vocabulary", "Kanji", "Grammar", "Sentences"] {
        db.execute("INSERT INTO decks(name) VALUES(?)", [d])?;
    }
    db.execute_batch(
        "INSERT INTO decks(name) VALUES('Genki I');UPDATE decks SET parent=5 WHERE id<=4;",
    )?;
    for (i, line) in include_str!("demo.tsv").lines().enumerate() {
        let f = line.split('\t').collect::<Vec<_>>();
        let deck: i64 = f[0].parse()?;
        db.execute("INSERT INTO notes(deck,front,reading,meaning,extra,tags,kind) VALUES(?,?,?,?,?,'genki/01',?)",params![deck,f[1],f[2],f[3],f[4],["Vocabulary","Kanji","Grammar","Basic"][deck as usize-1]])?;
        db.execute(
            "INSERT INTO cards(note) VALUES(?)",
            [db.last_insert_rowid()],
        )?;
        if i % 3 != 1 {
            let age = if i % 3 == 0 { 86400 * 4 } else { 600 };
            db.execute(
                "UPDATE cards SET due=?,last=?,stability=3,difficulty=5 WHERE id=?",
                params![now - 5, now - age, i + 1],
            )?;
        }
    }
    db.execute_batch("UPDATE notes SET tags='genki/02' WHERE id%2=0;UPDATE notes SET tags='genki/02 noun' WHERE deck=1 AND id%2=0;UPDATE notes SET tags='genki/01 noun' WHERE id=1;")?;
    db.execute_batch("UPDATE notes SET ru='Свет солнца сквозь листву',translation='The sunlight through the trees is beautiful.' WHERE id=1;
        UPDATE notes SET ru='Студент' WHERE id=2;
        UPDATE notes SET ru='Луна',onyomi='ゲツ・ガツ',kunyomi='つき' WHERE front='月';
        UPDATE notes SET ru='Гора',onyomi='サン',kunyomi='やま' WHERE front='山';")?;
    for (i, n) in [12, 22, 15, 28, 18, 31, 9].iter().enumerate() {
        for j in 0..*n {
            db.execute(
                "INSERT INTO reviews(card,at,rating,last,elapsed_ms) VALUES(?,?,?, ?,?)",
                params![
                    j % 12 + 1,
                    now - (6 - i as i64) * 86400,
                    [3, 3, 2, 3, 4, 3, 1, 3, 3, 4][j as usize % 10],
                    now - 86400 * 10,
                    3000 + (j * 1733) % 7000
                ],
            )?;
        }
    }
    Ok(())
}
