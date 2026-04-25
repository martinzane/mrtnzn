# Restoration steps for gitea

```sh

restic restore <snapshot-id> --target /path/to/restore

cd /srv/gitea
docker compose down
docker compose up -d db
cd data
unzip gitea-dump.zip -d gitea-restore
cd gitea-restore
sudo docker exec -it gitea-db psql -U "$GITEA_DB_USER" -d postgres -c "DROP DATABASE IF EXISTS $GITEA_DB_NAME;"
sudo docker exec -it gitea-db psql -U "$GITEA_DB_USER" -d postgres -c "CREATE DATABASE $GITEA_DB_NAME OWNER $GITEA_DB_USER;"
sudo cat gitea-db.sql | sudo docker exec -i gitea-db psql -U "$GITEA_DB_USER" -d "$GITEA_DB_NAME"

rm -rf $MAIN_BASE_DIR/gitea/data/gitea/*
cp -r ./data/* /srv/gitea/data/gitea
sudo chown -R $GITEA_USER:$GITEA_USER $MAIN_BASE_DIR/gitea/data

rm -rf $MAIN_BASE_DIR/gitea/data/git/repositories/*
cp -r ./repos/* /srv/gitea/data/git/repositories
sudo chown -R $GITEA_USER:$GITEA_USER $MAIN_BASE_DIR/gitea/data/git/repositories

cd /srv/gitea
sudo docker compose up -d
sudo docker exec --user git -it gitea bash
/usr/local/bin/gitea -c '/data/gitea/conf/app.ini' admin regenerate hooks
exit

cd data
rm -rf gitea-rstore
rm gitea-dump.zip
```