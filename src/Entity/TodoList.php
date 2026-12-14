<?php

namespace App\Entity;

use App\Repository\TodoListRepository;
use Doctrine\Common\Collections\ArrayCollection;
use Doctrine\Common\Collections\Collection;
use Doctrine\ORM\Mapping as ORM;
use Symfony\Component\Validator\Constraints as Assert;

#[ORM\Entity(repositoryClass: TodoListRepository::class)]
#[ORM\Table(name: 'todo_lists')]
class TodoList
{
    #[ORM\Id]
    #[ORM\GeneratedValue]
    #[ORM\Column]
    private ?int $id = null;

    #[ORM\Column(length: 255)]
    #[Assert\NotBlank(message: 'O título é obrigatório.')]
    #[Assert\Length(max: 255)]
    private string $title = '';

    #[ORM\ManyToOne]
    #[ORM\JoinColumn(nullable: false, onDelete: 'CASCADE')]
    private User $owner;

    /** Usuários com quem a lista foi compartilhada */
    #[ORM\ManyToMany(targetEntity: User::class)]
    #[ORM\JoinTable(name: 'todo_list_shares')]
    #[ORM\JoinColumn(onDelete: 'CASCADE')]
    #[ORM\InverseJoinColumn(onDelete: 'CASCADE')]
    private Collection $sharedWith;

    /** @var Collection<int, Task> */
    #[ORM\OneToMany(targetEntity: Task::class, mappedBy: 'list', cascade: ['persist'], orphanRemoval: true)]
    #[ORM\OrderBy(['createdAt' => 'ASC'])]
    private Collection $tasks;

    #[ORM\Column]
    private \DateTimeImmutable $createdAt;

    public function __construct(string $title, User $owner)
    {
        $this->title = $title;
        $this->owner = $owner;
        $this->sharedWith = new ArrayCollection();
        $this->tasks = new ArrayCollection();
        $this->createdAt = new \DateTimeImmutable();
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

    public function getOwner(): User
    {
        return $this->owner;
    }

    public function isOwnedBy(User $user): bool
    {
        return $this->owner === $user;
    }

    /** @return Collection<int, User> */
    public function getSharedWith(): Collection
    {
        return $this->sharedWith;
    }

    public function isSharedWith(User $user): bool
    {
        return $this->sharedWith->contains($user);
    }

    /** Dono ou alguém com quem a lista foi compartilhada */
    public function canBeAccessedBy(User $user): bool
    {
        return $this->isOwnedBy($user) || $this->isSharedWith($user);
    }

    public function shareWith(User $user): static
    {
        if (!$this->isOwnedBy($user) && !$this->isSharedWith($user)) {
            $this->sharedWith->add($user);
        }

        return $this;
    }

    public function unshareWith(User $user): static
    {
        $this->sharedWith->removeElement($user);

        return $this;
    }

    /** @return Collection<int, Task> */
    public function getTasks(): Collection
    {
        return $this->tasks;
    }

    public function addTask(Task $task): static
    {
        if (!$this->tasks->contains($task)) {
            $this->tasks->add($task);
        }

        return $this;
    }

    public function removeTask(Task $task): static
    {
        $this->tasks->removeElement($task);

        return $this;
    }

    public function getCreatedAt(): \DateTimeImmutable
    {
        return $this->createdAt;
    }
}
