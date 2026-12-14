<?php

declare(strict_types=1);

namespace DoctrineMigrations;

use Doctrine\DBAL\Schema\Schema;
use Doctrine\Migrations\AbstractMigration;

final class Version20261214000000 extends AbstractMigration
{
    public function getDescription(): string
    {
        return 'Cria as tabelas users, todo_lists, todo_list_shares e tasks';
    }

    public function up(Schema $schema): void
    {
        $this->addSql('CREATE TABLE users (id INT AUTO_INCREMENT NOT NULL, email VARCHAR(180) NOT NULL, roles JSON NOT NULL, password VARCHAR(255) NOT NULL, created_at DATETIME NOT NULL, UNIQUE INDEX UNIQ_1483A5E9E7927C74 (email), PRIMARY KEY (id)) DEFAULT CHARACTER SET utf8mb4');
        $this->addSql('CREATE TABLE todo_lists (id INT AUTO_INCREMENT NOT NULL, title VARCHAR(255) NOT NULL, created_at DATETIME NOT NULL, owner_id INT NOT NULL, INDEX IDX_857143367E3C61F9 (owner_id), PRIMARY KEY (id)) DEFAULT CHARACTER SET utf8mb4');
        $this->addSql('CREATE TABLE todo_list_shares (todo_list_id INT NOT NULL, user_id INT NOT NULL, INDEX IDX_614FFA2FE8A7DCFA (todo_list_id), INDEX IDX_614FFA2FA76ED395 (user_id), PRIMARY KEY (todo_list_id, user_id)) DEFAULT CHARACTER SET utf8mb4');
        $this->addSql('CREATE TABLE tasks (id INT AUTO_INCREMENT NOT NULL, title VARCHAR(255) NOT NULL, done TINYINT DEFAULT 0 NOT NULL, completed_at DATETIME DEFAULT NULL, created_at DATETIME NOT NULL, list_id INT NOT NULL, INDEX IDX_505865973DAE168B (list_id), PRIMARY KEY (id)) DEFAULT CHARACTER SET utf8mb4');
        $this->addSql('ALTER TABLE todo_lists ADD CONSTRAINT FK_857143367E3C61F9 FOREIGN KEY (owner_id) REFERENCES users (id) ON DELETE CASCADE');
        $this->addSql('ALTER TABLE todo_list_shares ADD CONSTRAINT FK_614FFA2FE8A7DCFA FOREIGN KEY (todo_list_id) REFERENCES todo_lists (id) ON DELETE CASCADE');
        $this->addSql('ALTER TABLE todo_list_shares ADD CONSTRAINT FK_614FFA2FA76ED395 FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE');
        $this->addSql('ALTER TABLE tasks ADD CONSTRAINT FK_505865973DAE168B FOREIGN KEY (list_id) REFERENCES todo_lists (id) ON DELETE CASCADE');
    }

    public function down(Schema $schema): void
    {
        $this->addSql('ALTER TABLE tasks DROP FOREIGN KEY FK_505865973DAE168B');
        $this->addSql('ALTER TABLE todo_list_shares DROP FOREIGN KEY FK_614FFA2FA76ED395');
        $this->addSql('ALTER TABLE todo_list_shares DROP FOREIGN KEY FK_614FFA2FE8A7DCFA');
        $this->addSql('ALTER TABLE todo_lists DROP FOREIGN KEY FK_857143367E3C61F9');
        $this->addSql('DROP TABLE tasks');
        $this->addSql('DROP TABLE todo_list_shares');
        $this->addSql('DROP TABLE todo_lists');
        $this->addSql('DROP TABLE users');
    }
}
