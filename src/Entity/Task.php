<?php

namespace App\Entity;

use App\Repository\TaskRepository;
use Doctrine\ORM\Mapping as ORM;
use Symfony\Component\Validator\Constraints as Assert;

#[ORM\Entity(repositoryClass: TaskRepository::class)]
#[ORM\Table(name: 'tasks')]
class Task
{
    #[ORM\Id]
    #[ORM\GeneratedValue]
    #[ORM\Column]
    private ?int $id = null;

    #[ORM\Column(length: 255)]
    #[Assert\NotBlank(message: 'O título é obrigatório.')]
    #[Assert\Length(max: 255)]
    private string $title = '';

    #[ORM\Column(options: ['default' => false])]
    private bool $done = false;

    #[ORM\Column(nullable: true)]
    private ?\DateTimeImmutable $completedAt = null;

    #[ORM\ManyToOne(inversedBy: 'tasks')]
    #[ORM\JoinColumn(nullable: false, onDelete: 'CASCADE')]
    private TodoList $list;

    #[ORM\Column]
    private \DateTimeImmutable $createdAt;

    public function __construct(string $title, TodoList $list)
    {
        $this->title = $title;
        $this->list = $list;
        $this->createdAt = new \DateTimeImmutable();
        $list->addTask($this);
    }

    public function getId(): ?int
    {
        return $this->id;
    }

    public function getTitle(): string
    {
        return $this->title;
    }

    public function setTitle(string $title): static
    {
        $this->title = $title;

        return $this;
    }

    public function isDone(): bool
    {
        return $this->done;
    }

    /** Conclui (true) ou reabre (false) a tarefa */
    public function setDone(bool $done): static
    {
        if ($done && !$this->done) {
            $this->completedAt = new \DateTimeImmutable();
        } elseif (!$done) {
            $this->completedAt = null;
        }
        $this->done = $done;

        return $this;
    }

    public function getCompletedAt(): ?\DateTimeImmutable
    {
        return $this->completedAt;
    }

    public function getList(): TodoList
    {
        return $this->list;
    }

    public function getCreatedAt(): \DateTimeImmutable
    {
        return $this->createdAt;
    }
}
