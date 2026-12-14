<?php

namespace App\Repository;

use App\Entity\TodoList;
use App\Entity\User;
use Doctrine\Bundle\DoctrineBundle\Repository\ServiceEntityRepository;
use Doctrine\Persistence\ManagerRegistry;

/**
 * @extends ServiceEntityRepository<TodoList>
 */
class TodoListRepository extends ServiceEntityRepository
{
    public function __construct(ManagerRegistry $registry)
    {
        parent::__construct($registry, TodoList::class);
    }

    /**
     * Listas que o usuário possui ou que foram compartilhadas com ele.
     *
     * @return list<TodoList>
     */
    public function findAccessibleBy(User $user): array
    {
        return $this->createQueryBuilder('l')
            ->leftJoin('l.sharedWith', 's')
            ->where('l.owner = :user OR s = :user')
            ->setParameter('user', $user)
            ->distinct()
            ->orderBy('l.createdAt', 'DESC')
            ->getQuery()
            ->getResult();
    }
}
